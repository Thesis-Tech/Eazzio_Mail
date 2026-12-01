import { MailAcceptedEvent } from '@eazzio/contracts';

export type RealtimeEventType =
  | 'MAIL_ARRIVED'
  | 'MAIL_ACCEPTED'
  | 'MAIL_READ'
  | 'THREAD_DELETED'
  | 'THREAD_MOVED'
  | 'BADGE_UPDATED'
  | 'QUOTA_WARNING';

export interface RealtimeMessage {
  type: RealtimeEventType;
  payload: Record<string, unknown>;
  timestamp: string;
}

export class NotificationChannelManager {
  public static getMailboxChannel(mailboxId: string): string {
    return `mailbox:${mailboxId}:events`;
  }

  public static createMailArrivedPayload(
    messageId: string,
    from: string,
    subject: string,
    threadId?: string,
  ): RealtimeMessage {
    return {
      type: 'MAIL_ARRIVED',
      payload: {
        messageId,
        from,
        subject,
        threadId: threadId || messageId,
      },
      timestamp: new Date().toISOString(),
    };
  }

  public static createMailAcceptedPayload(event: MailAcceptedEvent): RealtimeMessage {
    return {
      type: 'MAIL_ACCEPTED',
      payload: {
        eventId: event.eventId,
        messageId: event.messageId,
        mailboxId: event.mailboxId,
        folderId: event.folderId,
        fromAddress: event.fromAddress,
        subject: event.subject,
        sizeBytes: event.sizeBytes,
        occurredAt: event.occurredAt,
      },
      timestamp: new Date().toISOString(),
    };
  }

  public static createMailReadPayload(
    mailboxId: string,
    threadId: string,
    isRead: boolean,
    messageId?: string,
  ): RealtimeMessage {
    return {
      type: 'MAIL_READ',
      payload: {
        mailboxId,
        threadId,
        messageId: messageId || threadId,
        isRead,
      },
      timestamp: new Date().toISOString(),
    };
  }

  public static createThreadDeletedPayload(
    mailboxId: string,
    threadId: string,
  ): RealtimeMessage {
    return {
      type: 'THREAD_DELETED',
      payload: {
        mailboxId,
        threadId,
      },
      timestamp: new Date().toISOString(),
    };
  }

  public static createThreadMovedPayload(
    mailboxId: string,
    threadId: string,
    targetFolder: string,
  ): RealtimeMessage {
    return {
      type: 'THREAD_MOVED',
      payload: {
        mailboxId,
        threadId,
        targetFolder,
      },
      timestamp: new Date().toISOString(),
    };
  }

  public static createQuotaWarningPayload(
    mailboxId: string,
    usedBytes: bigint,
    quotaBytes: bigint,
  ): RealtimeMessage {
    const percentage = Number((usedBytes * 100n) / quotaBytes);
    return {
      type: 'QUOTA_WARNING',
      payload: {
        mailboxId,
        usedBytes: usedBytes.toString(),
        quotaBytes: quotaBytes.toString(),
        percentage,
      },
      timestamp: new Date().toISOString(),
    };
  }
}
