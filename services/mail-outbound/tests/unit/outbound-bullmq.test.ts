import { describe, it, expect } from 'vitest';
import crypto from 'crypto';
import {
  OutboundBullQueueManager,
  InMemoryIdempotencyStore,
  OutboundJobPayload,
} from '../../src/application/outbound-bullmq-queue.js';
import {
  OutboundQueueRepository,
  OutboundQueueItem,
  OutboundDeliveryState,
} from '../../src/repositories/outbound-queue-repository.js';
import { Message, MessageRepository } from '@eazzio/domain';
import { MemoryStorageAdapter } from '@eazzio/infra-adapters';
import { OutboundMailProvider, SendMailParams, SendMailResult } from '../../src/provider/outbound-provider.interface.js';

class MockOutboundQueueRepository implements OutboundQueueRepository {
  public items: Map<string, OutboundQueueItem> = new Map();

  public async enqueue(item: OutboundQueueItem): Promise<void> {
    this.items.set(item.id, item);
  }

  public async fetchPending(batchSize: number): Promise<OutboundQueueItem[]> {
    return Array.from(this.items.values())
      .filter((i) => (i.state === 'queued' || i.state === 'retrying') && i.nextAttemptAt <= new Date())
      .slice(0, batchSize);
  }

  public async updateState(
    id: string,
    state: OutboundDeliveryState,
    attemptCount: number,
    nextAttemptAt: Date,
    lastError?: string | null,
  ): Promise<void> {
    const item = this.items.get(id);
    if (item) {
      item.state = state;
      item.attemptCount = attemptCount;
      item.nextAttemptAt = nextAttemptAt;
      item.lastError = lastError;
    }
  }

  public async findById(id: string): Promise<OutboundQueueItem | null> {
    return this.items.get(id) || null;
  }

  public async cancelByMessageId(messageId: string): Promise<boolean> {
    for (const item of this.items.values()) {
      if (item.messageId === messageId) {
        item.state = 'cancelled';
        return true;
      }
    }
    return false;
  }

  public async cancelById(id: string): Promise<boolean> {
    const item = this.items.get(id);
    if (item) {
      item.state = 'cancelled';
      return true;
    }
    return false;
  }
}

class MockMessageRepository implements MessageRepository {
  public messages: Map<string, Message> = new Map();
  public deliveryStates: Map<string, string> = new Map();

  public async findById(id: string): Promise<Message | null> {
    return this.messages.get(id) || null;
  }

  public async updateDeliveryState(id: string, state: string): Promise<void> {
    this.deliveryStates.set(id, state);
  }

  public async save(message: Message): Promise<void> {
    this.messages.set(message.id, message);
  }

  public async findByThreadId(): Promise<Message[]> { return []; }
  public async findByMessageIdHeader(): Promise<Message | null> { return null; }
  public async updateFolder(): Promise<void> {}
  public async batchUpdateFlags(): Promise<void> {}
  public async hardDelete(): Promise<void> {}
}

class MockOutboundProvider implements OutboundMailProvider {
  public name = 'MockOutboundProvider';
  public shouldSucceed = true;
  public errorMessage = 'Temporary 421 Service Unavailable';
  public sentParams: SendMailParams[] = [];

  public async send(params: SendMailParams): Promise<SendMailResult> {
    this.sentParams.push(params);
    if (this.shouldSucceed) {
      return { success: true, messageId: `<sent-${params.messageId}@eazzio.com>` };
    }
    return { success: false, error: this.errorMessage };
  }
}

describe('OutboundBullQueueManager (BullMQ/Redis Idempotency, DKIM Signing, Exponential Backoff)', () => {
  const dkimKey = crypto.generateKeyPairSync('rsa', {
    modulusLength: 2048,
    publicKeyEncoding: { type: 'spki', format: 'pem' },
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  });

  it('guarantees idempotency and prevents duplicate sends for the same idempotencyKey', async () => {
    const queueRepo = new MockOutboundQueueRepository();
    const messageRepo = new MockMessageRepository();
    const storage = new MemoryStorageAdapter();
    const cache = new InMemoryIdempotencyStore();
    const provider = new MockOutboundProvider();

    const manager = new OutboundBullQueueManager(queueRepo, messageRepo, storage, cache, provider);

    const message = new Message({
      id: 'msg-idem-1',
      mailboxId: 'mb-1',
      folderId: 'fld-sent',
      threadId: 'th-1',
      fromAddress: 'sender@eazzio.com',
      toAddresses: ['recipient@client.com'],
      subject: 'Idempotency Test Message',
      rawObjectKey: 'raw.eml',
      sizeBytes: 100,
      deliveryState: 'queued',
      createdAt: new Date(),
    });
    await messageRepo.save(message);

    const jobPayload: OutboundJobPayload = {
      queueId: 'q-101',
      messageId: 'msg-idem-1',
      recipientAddress: 'recipient@client.com',
      domainName: 'eazzio.com',
      dkimSelector: 'default',
      dkimPrivateKeyPem: dkimKey.privateKey,
      attemptCount: 0,
      idempotencyKey: 'idempotency-key-unique-999',
    };

    // First send succeeds
    const result1 = await manager.processJob(jobPayload);
    expect(result1.status).toBe('delivered');
    expect(provider.sentParams).toHaveLength(1);

    // Verify DKIM signature was applied to rawMime
    const sentMime = provider.sentParams[0]!.rawMime.toString('utf-8');
    expect(sentMime).toContain('DKIM-Signature:');
    expect(sentMime).toContain('d=eazzio.com');

    // Duplicate attempt with the exact same idempotency key is immediately suppressed
    const result2 = await manager.processJob(jobPayload);
    expect(result2.status).toBe('duplicate_suppressed');
    expect(result2.error).toContain('Duplicate send suppressed');
    expect(provider.sentParams).toHaveLength(1); // Provider NOT called a second time
  });

  it('retries temporary SMTP failures with exponential backoff', async () => {
    const queueRepo = new MockOutboundQueueRepository();
    const messageRepo = new MockMessageRepository();
    const storage = new MemoryStorageAdapter();
    const cache = new InMemoryIdempotencyStore();
    const provider = new MockOutboundProvider();
    provider.shouldSucceed = false; // Trigger SMTP temporary failure

    const manager = new OutboundBullQueueManager(queueRepo, messageRepo, storage, cache, provider);

    const message = new Message({
      id: 'msg-retry-1',
      mailboxId: 'mb-1',
      folderId: 'fld-sent',
      threadId: 'th-1',
      fromAddress: 'sender@eazzio.com',
      toAddresses: ['retry@client.com'],
      subject: 'Retry Test Message',
      rawObjectKey: 'raw.eml',
      sizeBytes: 100,
      deliveryState: 'queued',
      createdAt: new Date(),
    });
    await messageRepo.save(message);

    const jobPayload: OutboundJobPayload = {
      queueId: 'q-201',
      messageId: 'msg-retry-1',
      recipientAddress: 'retry@client.com',
      domainName: 'eazzio.com',
      attemptCount: 0,
      idempotencyKey: 'idemp-retry-1',
    };

    const result = await manager.processJob(jobPayload);
    expect(result.status).toBe('retrying');
    expect(result.attemptCount).toBe(1);
    expect(result.nextAttemptAt).toBeDefined();
    // First retry backoff: 30s * 2^1 = 60s
    const diffSeconds = (result.nextAttemptAt!.getTime() - Date.now()) / 1000;
    expect(diffSeconds).toBeGreaterThanOrEqual(55);
    expect(diffSeconds).toBeLessThanOrEqual(65);
  });

  it('marks job as bounced when retry attempts reach max limit', async () => {
    const queueRepo = new MockOutboundQueueRepository();
    const messageRepo = new MockMessageRepository();
    const storage = new MemoryStorageAdapter();
    const cache = new InMemoryIdempotencyStore();
    const provider = new MockOutboundProvider();
    provider.shouldSucceed = false;

    const manager = new OutboundBullQueueManager(queueRepo, messageRepo, storage, cache, provider);

    const message = new Message({
      id: 'msg-exhaust-1',
      mailboxId: 'mb-1',
      folderId: 'fld-sent',
      threadId: 'th-1',
      fromAddress: 'sender@eazzio.com',
      toAddresses: ['deadletter@client.com'],
      subject: 'Dead Letter Test Message',
      rawObjectKey: 'raw.eml',
      sizeBytes: 100,
      deliveryState: 'retrying',
      createdAt: new Date(),
    });
    await messageRepo.save(message);

    const jobPayload: OutboundJobPayload = {
      queueId: 'q-301',
      messageId: 'msg-exhaust-1',
      recipientAddress: 'deadletter@client.com',
      domainName: 'eazzio.com',
      attemptCount: 7, // 8th attempt will exceed max limit
      idempotencyKey: 'idemp-exhaust-1',
    };

    const result = await manager.processJob(jobPayload);
    expect(result.status).toBe('bounced');
    expect(result.attemptCount).toBe(8);
    expect(result.event).toBeDefined();
    expect(result.event?.recipientAddress).toBe('deadletter@client.com');
  });
});
