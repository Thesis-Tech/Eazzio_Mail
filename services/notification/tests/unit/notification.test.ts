import { describe, it, expect } from 'vitest';
import { NotificationService } from '../../src/application/notification-service.js';
import { NotificationChannelManager, RealtimeMessage } from '../../src/domain/notification-channel.js';
import { MailAcceptedEvent } from '@eazzio/contracts';

describe('Notification Service & Realtime Channels (Step 11 Realtime WebSocket Broker)', () => {
  it('should format mailbox channel name', () => {
    expect(NotificationChannelManager.getMailboxChannel('mbx-123')).toBe('mailbox:mbx-123:events');
  });

  it('should publish MAIL_ACCEPTED and MAIL_ARRIVED messages upon MailAcceptedEvent', async () => {
    const published: Array<{ channel: string; message: RealtimeMessage }> = [];
    const mockPublisher = {
      publish: async (channel: string, message: RealtimeMessage) => {
        published.push({ channel, message });
      },
    };

    const service = new NotificationService(mockPublisher);
    const event: MailAcceptedEvent = {
      eventId: 'evt-1',
      occurredAt: new Date().toISOString(),
      messageId: 'msg-999',
      mailboxId: 'mbx-1',
      folderId: 'fld-inbox',
      fromAddress: 'sender@example.com',
      subject: 'Urgent Update',
      sizeBytes: 1024,
    };

    await service.handleMailAccepted(event);
    expect(published.length).toBe(2);
    expect(published[0]!.channel).toBe('mailbox:mbx-1:events');
    expect(published[0]!.message.type).toBe('MAIL_ACCEPTED');
    expect(published[0]!.message.payload.messageId).toBe('msg-999');

    expect(published[1]!.channel).toBe('mailbox:mbx-1:events');
    expect(published[1]!.message.type).toBe('MAIL_ARRIVED');
  });

  it('should publish MAIL_READ event with isRead state and threadId', async () => {
    const published: Array<{ channel: string; message: RealtimeMessage }> = [];
    const mockPublisher = {
      publish: async (channel: string, message: RealtimeMessage) => {
        published.push({ channel, message });
      },
    };

    const service = new NotificationService(mockPublisher);
    await service.handleMailRead('mbx-1', 'th-100', true);

    expect(published).toHaveLength(1);
    expect(published[0]!.channel).toBe('mailbox:mbx-1:events');
    expect(published[0]!.message.type).toBe('MAIL_READ');
    expect(published[0]!.message.payload.threadId).toBe('th-100');
    expect(published[0]!.message.payload.isRead).toBe(true);
  });

  it('should publish THREAD_DELETED event', async () => {
    const published: Array<{ channel: string; message: RealtimeMessage }> = [];
    const mockPublisher = {
      publish: async (channel: string, message: RealtimeMessage) => {
        published.push({ channel, message });
      },
    };

    const service = new NotificationService(mockPublisher);
    await service.handleThreadDeleted('mbx-1', 'th-deleted-1');

    expect(published).toHaveLength(1);
    expect(published[0]!.channel).toBe('mailbox:mbx-1:events');
    expect(published[0]!.message.type).toBe('THREAD_DELETED');
    expect(published[0]!.message.payload.threadId).toBe('th-deleted-1');
  });

  it('should publish THREAD_MOVED event', async () => {
    const published: Array<{ channel: string; message: RealtimeMessage }> = [];
    const mockPublisher = {
      publish: async (channel: string, message: RealtimeMessage) => {
        published.push({ channel, message });
      },
    };

    const service = new NotificationService(mockPublisher);
    await service.handleThreadMoved('mbx-1', 'th-moved-1', 'archive');

    expect(published).toHaveLength(1);
    expect(published[0]!.channel).toBe('mailbox:mbx-1:events');
    expect(published[0]!.message.type).toBe('THREAD_MOVED');
    expect(published[0]!.message.payload.targetFolder).toBe('archive');
  });

  it('should trigger QUOTA_WARNING message when used >= 90%', async () => {
    const published: Array<{ channel: string; message: RealtimeMessage }> = [];
    const mockPublisher = {
      publish: async (channel: string, message: RealtimeMessage) => {
        published.push({ channel, message });
      },
    };

    const service = new NotificationService(mockPublisher);
    // 950MB used out of 1000MB (95%)
    const triggered = await service.checkQuota('mbx-1', 950000000n, 1000000000n);
    expect(triggered).toBe(true);
    expect(published.length).toBe(1);
    expect(published[0]!.message.type).toBe('QUOTA_WARNING');
    expect(published[0]!.message.payload.percentage).toBe(95);
  });
});
