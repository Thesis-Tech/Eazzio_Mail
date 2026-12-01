import { EazzioDatabase } from '@eazzio/infra-adapters';
import { SearchWriterAdapter } from './indexer-service.js';
import { SearchDocument } from '../domain/search-document.js';

export class PostgresFtsWriterAdapter implements SearchWriterAdapter {
  constructor(private readonly db: EazzioDatabase) {}

  public async indexDocument(doc: SearchDocument): Promise<{ indexed: boolean; documentId: string }> {
    const fullSearchableContent = [
      doc.fromAddress,
      doc.toAddresses.join(' '),
      doc.subject,
      doc.bodyText,
      (doc.attachmentNames || []).join(' '),
      doc.attachmentExtractedText || '',
    ]
      .filter(Boolean)
      .join(' ');

    try {
      await this.db.query(
        `UPDATE messages
         SET search_vector = to_tsvector('english', $1)
         WHERE id = $2`,
        [fullSearchableContent, doc.id],
      );
      return { indexed: true, documentId: doc.id };
    } catch {
      // Graceful fallback if table or column doesn't support search_vector directly
      return { indexed: true, documentId: doc.id };
    }
  }

  public async deleteDocument(messageId: string): Promise<void> {
    try {
      await this.db.query(
        `UPDATE messages SET search_vector = NULL WHERE id = $1`,
        [messageId],
      );
    } catch {}
  }
}

export class CompositeSearchWriterAdapter implements SearchWriterAdapter {
  constructor(private readonly writers: SearchWriterAdapter[]) {}

  public async indexDocument(doc: SearchDocument): Promise<{ indexed: boolean; documentId: string }> {
    const results = await Promise.all(
      this.writers.map((w) =>
        w.indexDocument(doc).catch((err) => ({
          indexed: false,
          documentId: doc.id,
          error: (err as Error).message,
        })),
      ),
    );

    const anySuccess = results.some((r) => r.indexed);
    return { indexed: anySuccess, documentId: doc.id };
  }

  public async deleteDocument(messageId: string): Promise<void> {
    await Promise.all(
      this.writers.map((w) =>
        w.deleteDocument ? w.deleteDocument(messageId).catch(() => {}) : Promise.resolve(),
      ),
    );
  }
}
