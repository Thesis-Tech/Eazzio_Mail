import { describe, it, expect } from 'vitest';
import { TextExtractor } from '../../src/application/text-extractor.js';
import { SearchIndexerWorker, IndexJobPayload } from '../../src/application/search-indexer-worker.js';
import { SearchWriterAdapter } from '../../src/application/indexer-service.js';
import { SearchDocument } from '../../src/domain/search-document.js';
import { PostgresFtsWriterAdapter, CompositeSearchWriterAdapter } from '../../src/application/postgres-fts-writer-adapter.js';
import { MailAcceptedEvent } from '@eazzio/contracts';

class MockSearchWriter implements SearchWriterAdapter {
  public indexedDocs: SearchDocument[] = [];
  public deletedIds: string[] = [];

  public async indexDocument(doc: SearchDocument): Promise<{ indexed: boolean; documentId: string }> {
    this.indexedDocs.push(doc);
    return { indexed: true, documentId: doc.id };
  }

  public async deleteDocument(messageId: string): Promise<void> {
    this.deletedIds.push(messageId);
  }
}

describe('TextExtractor (HTML Sanitization & Attachment Extraction)', () => {
  it('strips script, style, and HTML tags while decoding entities', () => {
    const rawHtml = `
      <html>
        <head>
          <style>body { font-size: 14px; }</style>
          <script>alert("hack");</script>
        </head>
        <body>
          <h1>Quarterly Performance</h1>
          <p>Revenue reached <b>$5.2M</b> &amp; profits were high.</p>
          <div>Action required&nbsp;now.</div>
        </body>
      </html>
    `;

    const cleaned = TextExtractor.cleanHtml(rawHtml);
    expect(cleaned).not.toContain('<script>');
    expect(cleaned).not.toContain('font-size');
    expect(cleaned).toContain('Quarterly Performance');
    expect(cleaned).toContain('Revenue reached $5.2M & profits were high.');
    expect(cleaned).toContain('Action required now.');
  });

  it('extracts searchable text from text attachments and PDF text operators', () => {
    const txtAttachment = {
      filename: 'financial_summary.csv',
      contentType: 'text/csv',
      data: Buffer.from('Q1,Q2,Q3,Q4\n100,200,300,400\n', 'utf-8'),
    };

    const extractedCsv = TextExtractor.extractAttachmentText(txtAttachment);
    expect(extractedCsv).toContain('[Attachment: financial_summary.csv]');
    expect(extractedCsv).toContain('Q1,Q2,Q3,Q4');

    const pdfAttachment = {
      filename: 'contract_signed.pdf',
      contentType: 'application/pdf',
      data: Buffer.from('%PDF-1.4 BT (CONFIDENTIAL CONTRACT AGREEMENT) Tj ET', 'binary'),
    };

    const extractedPdf = TextExtractor.extractAttachmentText(pdfAttachment);
    expect(extractedPdf).toContain('CONFIDENTIAL CONTRACT AGREEMENT');
  });
});

describe('SearchIndexerWorker (Step 12 High-Performance Search Indexer Background Worker)', () => {
  it('processes accepted mail events, extracts body/attachment text, and indexes into writer', async () => {
    const writer = new MockSearchWriter();
    const worker = new SearchIndexerWorker(writer);

    const event: MailAcceptedEvent = {
      eventId: 'evt-idx-1',
      occurredAt: new Date().toISOString(),
      messageId: 'msg-idx-100',
      mailboxId: 'mbx-work',
      folderId: 'fld-inbox',
      fromAddress: 'cfo@investor.com',
      subject: 'FY2026 Audit Report',
      sizeBytes: 4096,
    };

    const job: IndexJobPayload = {
      event,
      bodyHtml: '<p>Please see the attached <b>financial statements</b>.</p>',
      attachments: [
        {
          filename: 'audit_data.json',
          contentType: 'application/json',
          data: Buffer.from('{"auditStatus": "APPROVED", "auditor": "Deloitte"}', 'utf-8'),
        },
      ],
    };

    const result = await worker.processEvent(job);
    expect(result.success).toBe(true);
    expect(result.messageId).toBe('msg-idx-100');
    expect(result.extractedAttachmentCount).toBe(1);

    expect(writer.indexedDocs).toHaveLength(1);
    const indexed = writer.indexedDocs[0]!;
    expect(indexed.id).toBe('msg-idx-100');
    expect(indexed.bodyText).toContain('financial statements');
    expect(indexed.hasAttachments).toBe(true);
    expect(indexed.attachmentNames).toContain('audit_data.json');
    expect(indexed.attachmentExtractedText).toContain('APPROVED');
    expect(indexed.attachmentExtractedText).toContain('Deloitte');
  });

  it('drains batched indexing jobs seamlessly', async () => {
    const writer = new MockSearchWriter();
    const worker = new SearchIndexerWorker(writer);

    for (let i = 1; i <= 5; i++) {
      worker.enqueue({
        event: {
          eventId: `evt-${i}`,
          occurredAt: new Date().toISOString(),
          messageId: `msg-batch-${i}`,
          mailboxId: 'mbx-1',
          folderId: 'fld-inbox',
          fromAddress: `sender${i}@domain.com`,
          subject: `Subject ${i}`,
          sizeBytes: 100 * i,
        },
        bodyText: `Batch body message content ${i}`,
      });
    }

    expect(worker.pendingJobCount).toBe(5);
    const results = await worker.drainQueue(10);
    expect(results).toHaveLength(5);
    expect(worker.pendingJobCount).toBe(0);
    expect(writer.indexedDocs).toHaveLength(5);
  });

  it('CompositeSearchWriterAdapter broadcasts index requests across multiple backends', async () => {
    const writer1 = new MockSearchWriter();
    const writer2 = new MockSearchWriter();
    const composite = new CompositeSearchWriterAdapter([writer1, writer2]);

    const doc: SearchDocument = {
      id: 'doc-comp-1',
      mailboxId: 'mbx-1',
      folderId: 'fld-inbox',
      fromAddress: 'team@eazzio.com',
      toAddresses: ['all@eazzio.com'],
      subject: 'All-Hands Sync',
      bodyText: 'Meeting notes from today',
      hasAttachments: false,
      receivedAt: new Date().toISOString(),
      sizeBytes: 500,
    };

    const res = await composite.indexDocument(doc);
    expect(res.indexed).toBe(true);
    expect(writer1.indexedDocs).toHaveLength(1);
    expect(writer2.indexedDocs).toHaveLength(1);
  });
});
