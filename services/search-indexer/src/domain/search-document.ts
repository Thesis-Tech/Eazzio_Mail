export interface SearchDocument {
  id: string; // messageId
  mailboxId: string;
  folderId: string;
  fromAddress: string;
  toAddresses: string[];
  subject: string;
  bodyText: string;
  snippet?: string;
  hasAttachments: boolean;
  attachmentNames?: string[];
  attachmentExtractedText?: string;
  receivedAt: string;
  sizeBytes: number;
}

export class SearchDocumentProjector {
  public static project(params: {
    messageId: string;
    mailboxId: string;
    folderId: string;
    fromAddress: string;
    toAddresses?: string[];
    subject: string;
    bodyText?: string;
    sizeBytes: number;
    occurredAt: string;
    hasAttachments?: boolean;
    attachmentNames?: string[];
    attachmentExtractedText?: string;
  }): SearchDocument {
    const body = params.bodyText || '';
    const snippet = body.slice(0, 160).replace(/\s+/g, ' ').trim();
    const hasAttachments = Boolean(
      params.hasAttachments || (params.attachmentNames && params.attachmentNames.length > 0),
    );

    return {
      id: params.messageId,
      mailboxId: params.mailboxId,
      folderId: params.folderId,
      fromAddress: params.fromAddress,
      toAddresses: params.toAddresses || [],
      subject: params.subject,
      bodyText: body,
      snippet,
      hasAttachments,
      attachmentNames: params.attachmentNames || [],
      attachmentExtractedText: params.attachmentExtractedText || '',
      receivedAt: params.occurredAt,
      sizeBytes: params.sizeBytes,
    };
  }
}
