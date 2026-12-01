export interface AttachmentPayload {
  filename: string;
  contentType: string;
  data: Buffer;
}

export class TextExtractor {
  /**
   * Strips HTML tags, scripts, and entities to produce clean searchable plain text.
   */
  public static cleanHtml(html: string): string {
    if (!html) return '';

    return html
      // Strip script and style blocks entirely
      .replace(/<script\b[^<]*(?:(?!<\/script>)<[^<]*)*<\/script>/gi, ' ')
      .replace(/<style\b[^<]*(?:(?!<\/style>)<[^<]*)*<\/style>/gi, ' ')
      // Replace breaks and paragraphs with whitespace
      .replace(/<br\s*[\/]?>/gi, '\n')
      .replace(/<\/p>/gi, '\n')
      .replace(/<\/div>/gi, '\n')
      .replace(/<\/tr>/gi, '\n')
      // Strip all remaining HTML tags
      .replace(/<[^>]+>/g, ' ')
      // Decode common HTML entities
      .replace(/&nbsp;/gi, ' ')
      .replace(/&amp;/gi, '&')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"')
      .replace(/&#39;/gi, "'")
      // Normalize whitespace
      .replace(/[ \t]+/g, ' ')
      .replace(/\n\s*\n/g, '\n')
      .trim();
  }

  /**
   * Extracts clean searchable text from email attachments.
   * Supports plain text, CSV, JSON, logs, markdown, and extracts textual tokens from PDF streams.
   */
  public static extractAttachmentText(attachment: AttachmentPayload): string {
    const filename = attachment.filename.toLowerCase();
    const contentType = attachment.contentType.toLowerCase();

    // 1. Plain text formats (.txt, .csv, .json, .log, .md, .xml, .tsv)
    if (
      contentType.startsWith('text/') ||
      contentType.includes('json') ||
      contentType.includes('csv') ||
      filename.endsWith('.txt') ||
      filename.endsWith('.csv') ||
      filename.endsWith('.json') ||
      filename.endsWith('.log') ||
      filename.endsWith('.md')
    ) {
      try {
        const textContent = attachment.data.toString('utf-8');
        return `[Attachment: ${attachment.filename}]\n${textContent.slice(0, 100000)}`;
      } catch {
        return `[Attachment: ${attachment.filename}]`;
      }
    }

    // 2. PDF Text Stream Extraction (extracts text strings enclosed in parens or text blocks)
    if (contentType.includes('pdf') || filename.endsWith('.pdf')) {
      try {
        const rawPdf = attachment.data.toString('binary');
        // Extract plain string literals inside PDF text operators (e.g. (text) Tj)
        const regex = /\(([^()]{2,100})\)\s*T[jJ]/g;
        const tokens: string[] = [];
        let match: RegExpExecArray | null;
        while ((match = regex.exec(rawPdf)) !== null) {
          if (match[1]) {
            tokens.push(match[1].trim());
          }
        }
        if (tokens.length > 0) {
          return `[Attachment: ${attachment.filename}]\n${tokens.join(' ').slice(0, 50000)}`;
        }
      } catch {
        // Fallback to filename tokenization
      }
    }

    // Default: index filename keywords
    return `[Attachment: ${attachment.filename}]`;
  }

  /**
   * Combines clean message text with all extracted attachment texts.
   */
  public static combineSearchableText(params: {
    subject: string;
    bodyText?: string;
    bodyHtml?: string;
    attachments?: AttachmentPayload[];
  }): { cleanBody: string; fullSearchableText: string; attachmentNames: string[] } {
    let cleanBody = params.bodyText ? params.bodyText.trim() : '';
    if (!cleanBody && params.bodyHtml) {
      cleanBody = this.cleanHtml(params.bodyHtml);
    }

    const attachmentNames: string[] = [];
    const attachmentExtractedTexts: string[] = [];

    if (params.attachments && params.attachments.length > 0) {
      for (const att of params.attachments) {
        attachmentNames.push(att.filename);
        const extracted = this.extractAttachmentText(att);
        if (extracted) {
          attachmentExtractedTexts.push(extracted);
        }
      }
    }

    const fullSearchableText = [
      params.subject,
      cleanBody,
      ...attachmentExtractedTexts,
    ]
      .filter(Boolean)
      .join('\n\n');

    return {
      cleanBody,
      fullSearchableText,
      attachmentNames,
    };
  }
}
