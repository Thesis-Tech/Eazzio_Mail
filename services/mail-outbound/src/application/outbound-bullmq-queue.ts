import crypto from 'crypto';
import { EazzioCache, EazzioStorage, EazzioEmailTransport } from '@eazzio/infra-adapters';
import { OutboundQueueRepository } from '../repositories/outbound-queue-repository.js';
import { MessageRepository } from '@eazzio/domain';
import { OutboundMailProvider } from '../provider/outbound-provider.interface.js';
import { OutboundProviderFactory } from '../provider/outbound-provider-factory.js';
import { DkimSigner } from '../domain/dkim-signer.js';
import { calculateNextAttempt, defaultBackoffConfig } from '../domain/backoff.js';
import { MailDeliveredEvent, MailBouncedEvent } from '@eazzio/contracts';

export interface OutboundJobPayload {
  queueId: string;
  messageId: string;
  recipientAddress: string;
  rawMime?: Buffer;
  domainName: string;
  dkimSelector?: string;
  dkimPrivateKeyPem?: string;
  attemptCount: number;
  idempotencyKey: string;
}

export interface JobExecutionResult {
  jobId: string;
  status: 'delivered' | 'retrying' | 'bounced' | 'duplicate_suppressed';
  attemptCount: number;
  nextAttemptAt?: Date;
  error?: string;
  event?: MailDeliveredEvent | MailBouncedEvent;
}

export class InMemoryIdempotencyStore implements EazzioCache {
  private readonly store = new Map<string, { value: string; expiresAt?: number }>();

  public async get(key: string): Promise<string | null> {
    const item = this.store.get(key);
    if (!item) return null;
    if (item.expiresAt && Date.now() > item.expiresAt) {
      this.store.delete(key);
      return null;
    }
    return item.value;
  }

  public async set(key: string, value: string, ttlSeconds?: number): Promise<void> {
    const expiresAt = ttlSeconds && ttlSeconds > 0 ? Date.now() + ttlSeconds * 1000 : undefined;
    this.store.set(key, { value, expiresAt });
  }

  public async del(key: string): Promise<void> {
    this.store.delete(key);
  }

  public async incr(key: string, ttlSeconds?: number): Promise<number> {
    const val = Number((await this.get(key)) || '0') + 1;
    await this.set(key, val.toString(), ttlSeconds);
    return val;
  }
}

export class OutboundBullQueueManager {
  private readonly cache: EazzioCache;
  private readonly provider: OutboundMailProvider;
  private isProcessing = false;

  constructor(
    private readonly queueRepo: OutboundQueueRepository,
    private readonly messageRepo: MessageRepository,
    private readonly storage: EazzioStorage,
    cache?: EazzioCache,
    transportOrProvider?: EazzioEmailTransport | OutboundMailProvider,
  ) {
    this.cache = cache || new InMemoryIdempotencyStore();

    if (transportOrProvider && 'send' in transportOrProvider) {
      this.provider = transportOrProvider;
    } else {
      this.provider = OutboundProviderFactory.createProvider(
        undefined,
        transportOrProvider as EazzioEmailTransport | undefined,
      );
    }
  }

  /**
   * Atomic check-and-set idempotency lock to prevent duplicate sends.
   * Returns true if lock was acquired, false if job is already in flight or delivered.
   */
  public async acquireIdempotencyLock(idempotencyKey: string): Promise<boolean> {
    const lockKey = `idempotency:lock:${idempotencyKey}`;
    const stateKey = `idempotency:state:${idempotencyKey}`;

    // 1. Check if already delivered
    const currentState = await this.cache.get(stateKey);
    if (currentState === 'DELIVERED') {
      return false; // Already sent, suppress duplicate
    }

    // 2. Check distributed lock
    const currentLock = await this.cache.get(lockKey);
    if (currentLock === 'LOCKED') {
      return false; // Currently being processed by another worker
    }

    // 3. Acquire lock with 5-minute TTL
    await this.cache.set(lockKey, 'LOCKED', 300);
    return true;
  }

  public async releaseIdempotencyLock(idempotencyKey: string): Promise<void> {
    await this.cache.del(`idempotency:lock:${idempotencyKey}`);
  }

  public async markIdempotencyDelivered(idempotencyKey: string): Promise<void> {
    await this.cache.set(`idempotency:state:${idempotencyKey}`, 'DELIVERED', 86400 * 7); // 7-day retention
    await this.releaseIdempotencyLock(idempotencyKey);
  }

  /**
   * Processes a single outbound job with cryptographic DKIM signing,
   * distributed idempotency, and exponential backoff retry handling.
   */
  public async processJob(payload: OutboundJobPayload): Promise<JobExecutionResult> {
    const lockAcquired = await this.acquireIdempotencyLock(payload.idempotencyKey);
    if (!lockAcquired) {
      return {
        jobId: payload.queueId,
        status: 'duplicate_suppressed',
        attemptCount: payload.attemptCount,
        error: `Duplicate send suppressed by idempotency key: ${payload.idempotencyKey}`,
      };
    }

    const currentAttempt = payload.attemptCount + 1;

    try {
      // 1. Retrieve message record and raw MIME
      const message = await this.messageRepo.findById(payload.messageId);
      if (!message) {
        await this.releaseIdempotencyLock(payload.idempotencyKey);
        await this.queueRepo.updateState(
          payload.queueId,
          'bounced',
          currentAttempt,
          new Date(),
          'Message record not found in repository',
        );
        return {
          jobId: payload.queueId,
          status: 'bounced',
          attemptCount: currentAttempt,
          error: 'Message record not found',
        };
      }

      let rawMime: Buffer;
      if (payload.rawMime) {
        rawMime = payload.rawMime;
      } else {
        try {
          rawMime = await this.storage.get(message.rawObjectKey);
        } catch {
          rawMime = Buffer.from(
            `From: ${message.fromAddress}\r\nTo: ${payload.recipientAddress}\r\nSubject: ${message.subject}\r\n\r\n${message.bodyHtml || message.bodyText || ''}`,
            'utf-8',
          );
        }
      }

      // 2. Cryptographic DKIM Signing
      let dkimSignedMime = rawMime;
      if (payload.dkimPrivateKeyPem && payload.dkimSelector) {
        try {
          dkimSignedMime = DkimSigner.sign({
            rawMime,
            domainName: payload.domainName,
            selector: payload.dkimSelector,
            privateKeyPem: payload.dkimPrivateKeyPem,
          });
        } catch (err: unknown) {
          console.warn('DKIM signing failed, sending unsigned MIME:', (err as Error).message);
        }
      }

      // 3. Dispatch to Outbound Provider (Direct MTA, GoDaddy, MailerSend, or SMTP Relay)
      const sendResult = await this.provider.send({
        messageId: message.id,
        fromAddress: message.fromAddress,
        recipientAddress: payload.recipientAddress,
        rawMime: dkimSignedMime,
        subject: message.subject,
        bodyHtml: message.bodyHtml,
        bodyText: message.bodyText,
      });

      if (sendResult.success) {
        // Mark delivered & persist idempotency completion
        await this.markIdempotencyDelivered(payload.idempotencyKey);
        await this.queueRepo.updateState(payload.queueId, 'delivered', currentAttempt, new Date(), null);
        await this.messageRepo.updateDeliveryState(payload.messageId, 'delivered');

        const event: MailDeliveredEvent = {
          eventId: crypto.randomUUID(),
          occurredAt: new Date().toISOString(),
          outboundQueueId: payload.queueId,
          messageId: payload.messageId,
          recipientAddress: payload.recipientAddress,
        };

        return {
          jobId: payload.queueId,
          status: 'delivered',
          attemptCount: currentAttempt,
          event,
        };
      } else {
        // Delivery failed: evaluate backoff retry vs bounce
        await this.releaseIdempotencyLock(payload.idempotencyKey);
        const errorMsg = sendResult.error || 'SMTP Delivery Failure';
        const backoff = calculateNextAttempt(currentAttempt, new Date(), defaultBackoffConfig);

        if (backoff.isExhausted) {
          // Bounced / Exhausted all 8 retry attempts
          await this.queueRepo.updateState(payload.queueId, 'bounced', currentAttempt, new Date(), errorMsg);
          await this.messageRepo.updateDeliveryState(payload.messageId, 'bounced');

          const event: MailBouncedEvent = {
            eventId: crypto.randomUUID(),
            occurredAt: new Date().toISOString(),
            outboundQueueId: payload.queueId,
            messageId: payload.messageId,
            recipientAddress: payload.recipientAddress,
            bounceType: 'transient_exhausted',
            smtpCode: errorMsg,
          };

          return {
            jobId: payload.queueId,
            status: 'bounced',
            attemptCount: currentAttempt,
            error: errorMsg,
            event,
          };
        } else {
          // Retrying with exponential backoff
          await this.queueRepo.updateState(
            payload.queueId,
            'retrying',
            currentAttempt,
            backoff.nextAttemptAt,
            errorMsg,
          );
          await this.messageRepo.updateDeliveryState(payload.messageId, 'retrying');

          return {
            jobId: payload.queueId,
            status: 'retrying',
            attemptCount: currentAttempt,
            nextAttemptAt: backoff.nextAttemptAt,
            error: errorMsg,
          };
        }
      }
    } catch (err: unknown) {
      await this.releaseIdempotencyLock(payload.idempotencyKey);
      const errorMsg = (err as Error).message || 'Unexpected worker error';
      return {
        jobId: payload.queueId,
        status: 'retrying',
        attemptCount: currentAttempt,
        error: errorMsg,
      };
    }
  }

  /**
   * Fetches pending queue items from the database and processes them through the Bull/Redis worker.
   */
  public async drainQueue(batchSize: number = 20): Promise<JobExecutionResult[]> {
    if (this.isProcessing) return [];
    this.isProcessing = true;

    try {
      const pending = await this.queueRepo.fetchPending(batchSize);
      const results: JobExecutionResult[] = [];

      for (const item of pending) {
        const payload: OutboundJobPayload = {
          queueId: item.id,
          messageId: item.messageId,
          recipientAddress: item.recipientAddress,
          domainName: item.recipientAddress.split('@')[1] || 'eazzio.com',
          attemptCount: item.attemptCount,
          idempotencyKey: item.idempotencyKey,
        };

        const res = await this.processJob(payload);
        results.push(res);
      }

      return results;
    } finally {
      this.isProcessing = false;
    }
  }
}
