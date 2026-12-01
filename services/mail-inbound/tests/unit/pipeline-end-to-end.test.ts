import { describe, it, expect, vi } from 'vitest';
import { MailSyncService } from '../../src/application/mail-sync-service.js';
import { InboundPipeline, InboundProcessInput } from '../../src/application/inbound-pipeline.js';
import { InboundMailProvider, RawInboundMessage } from '../../src/provider/inbound-provider.interface.js';
import { MailAcceptedEvent } from '@eazzio/contracts';

class MockInboundProvider implements InboundMailProvider {
  public providerName = 'MockProvider';
  private syncedUids: string[] = [];

  constructor(private readonly messages: RawInboundMessage[]) {}

  async fetchNewMessages(_folder: string, _limit: number): Promise<RawInboundMessage[]> {
    return this.messages;
  }

  async markSynchronized(uid: string, _folder: string): Promise<void> {
    this.syncedUids.push(uid);
  }

  getSynced(): string[] {
    return this.syncedUids;
  }
}

describe('Inbound Mail Delivery Pipeline & Services Integration', () => {
  it('processes raw MIME and triggers onMailAccepted event to notification/indexer subscribers', async () => {
    const rawMime = Buffer.from(
      'From: sender@example.com\r\nTo: recipient@eazzio.com\r\nSubject: Test Pipeline Email\r\n\r\nThis is a delivery test.',
    );

    const mockMessage: RawInboundMessage = {
      uid: 'uid-101',
      rawMime,
      from: 'sender@example.com',
      to: ['recipient@eazzio.com'],
    };

    const mockProvider = new MockInboundProvider([mockMessage]);

    const pipeline = new InboundPipeline();
    const dispatchedEvents: MailAcceptedEvent[] = [];

    const syncService = new MailSyncService(
      pipeline,
      mockProvider,
      async (event: MailAcceptedEvent, bodyText?: string) => {
        dispatchedEvents.push(event);
      },
    );

    const result = await syncService.sync('INBOX', 10);

    expect(result.success).toBe(true);
    expect(result.imported).toBe(1);
    expect(mockProvider.getSynced()).toContain('uid-101');
    expect(dispatchedEvents.length).toBe(1);
    expect(dispatchedEvents[0].subject).toBe('Test Pipeline Email');
    expect(dispatchedEvents[0].fromAddress).toBe('sender@example.com');
  });
});
