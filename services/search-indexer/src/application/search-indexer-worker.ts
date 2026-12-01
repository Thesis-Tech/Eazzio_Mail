import { MailAcceptedEvent } from '@eazzio/contracts';
import { SearchWriterAdapter } from './indexer-service.js';
import { SearchDocumentProjector, SearchDocument } from '../domain/search-document.js';
import { TextExtractor, AttachmentPayload } from './text-extractor.js';
import { EazzioStorage } from '@eazzio/infra-adapters';

export interface IndexJobPayload {
  event: MailAcceptedEvent;
  bodyText?: string;
  bodyHtml?: string;
  attachments?: AttachmentPayload[];
  rawObjectKey?: string;
}

export interface IndexJobResult {
  messageId: string;
  success: boolean;
  documentId: string;
  durationMs: number;
  extractedAttachmentCount: number;
  indexedLength: number;
  error?: string;
}

export class SearchIndexerWorker {
  private isRunning = false;
  private readonly jobQueue: IndexJobPayload[] = [];

  constructor(
    private readonly searchWriter: SearchWriterAdapter,
    private readonly storage?: EazzioStorage,
  ) {}

  /**
   * Enqueues an accepted email event for background search indexation.
   */
  public enqueue(job: IndexJobPayload): void {
    this.jobQueue.push(job);
  }

  public get pendingJobCount(): number {
    return this.jobQueue.length;
  }

  /**
   * Processes a single email event: extracts clean body and attachment text,
   * constructs the search document, and indexes it into OpenSearch / Postgres FTS.
   */
  public async processEvent(job: IndexJobPayload): Promise<IndexJobResult> {
    const startTime = Date.now();
    const event = job.event;

    try {
      if (job.rawObjectKey && this.storage && !job.bodyText && !job.bodyHtml) {
        try {
          const rawBuffer = await this.storage.get(job.rawObjectKey);
          job.bodyText = rawBuffer.toString('utf-8');
        } catch {}
      }

      // 1. Clean body and extract attachment text
      const extracted = TextExtractor.combineSearchableText({
        subject: event.subject,
        bodyText: job.bodyText,
        bodyHtml: job.bodyHtml,
        attachments: job.attachments,
      });

      // 2. Construct clean search document
      const doc: SearchDocument = SearchDocumentProjector.project({
        messageId: event.messageId,
        mailboxId: event.mailboxId,
        folderId: event.folderId,
        fromAddress: event.fromAddress,
        subject: event.subject,
        bodyText: extracted.cleanBody,
        sizeBytes: event.sizeBytes,
        occurredAt: event.occurredAt,
        hasAttachments: extracted.attachmentNames.length > 0,
        attachmentNames: extracted.attachmentNames,
        attachmentExtractedText: extracted.fullSearchableText,
      });

      // 3. Write to Search Index (OpenSearch & PostgreSQL FTS)
      const writeResult = await this.searchWriter.indexDocument(doc);
      const durationMs = Date.now() - startTime;

      return {
        messageId: event.messageId,
        success: writeResult.indexed,
        documentId: writeResult.documentId,
        durationMs,
        extractedAttachmentCount: extracted.attachmentNames.length,
        indexedLength: extracted.fullSearchableText.length,
      };
    } catch (err: unknown) {
      const durationMs = Date.now() - startTime;
      const errorMsg = (err as Error).message || 'Indexing error';
      return {
        messageId: event.messageId,
        success: false,
        documentId: event.messageId,
        durationMs,
        extractedAttachmentCount: 0,
        indexedLength: 0,
        error: errorMsg,
      };
    }
  }

  /**
   * Drains and processes all pending search indexing jobs in batch.
   */
  public async drainQueue(batchSize: number = 50): Promise<IndexJobResult[]> {
    if (this.isRunning) return [];
    this.isRunning = true;

    try {
      const results: IndexJobResult[] = [];
      const batch = this.jobQueue.splice(0, batchSize);

      for (const job of batch) {
        const res = await this.processEvent(job);
        results.push(res);
      }

      return results;
    } finally {
      this.isRunning = false;
    }
  }
}
