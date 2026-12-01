import { describe, it, expect } from 'vitest';
import { InboundAuthVerifier } from '../../src/security/auth-verifier.js';
import { createLmtpServer } from '../../src/server.js';
import net from 'net';

describe('InboundAuthVerifier (SPF, DKIM, DMARC Automated Security Gate)', () => {
  it('passes SPF for localhost client IP automatically', async () => {
    const verifier = new InboundAuthVerifier();
    const result = await verifier.verifySpf({
      clientIp: '127.0.0.1',
      envelopeFrom: 'alice@external.com',
    });
    expect(result.status).toBe('pass');
  });

  it('evaluates DNS SPF records accurately with pass and softfail', async () => {
    const mockDns = async (name: string, type: string) => {
      if (name === 'partner.com' && type === 'TXT') {
        return ['v=spf1 ip4:198.51.100.25 ~all'];
      }
      return [];
    };

    const verifier = new InboundAuthVerifier({ dnsLookup: mockDns });

    const passResult = await verifier.verifySpf({
      clientIp: '198.51.100.25',
      envelopeFrom: 'billing@partner.com',
    });
    expect(passResult.status).toBe('pass');

    const softfailResult = await verifier.verifySpf({
      clientIp: '203.0.113.99',
      envelopeFrom: 'billing@partner.com',
    });
    expect(softfailResult.status).toBe('softfail');
  });

  it('parses DKIM headers and computes relaxed body hash', async () => {
    const verifier = new InboundAuthVerifier();
    const rawBody = 'Hello,\r\n\r\nThis is a test message.   \r\n\r\n\r\n';
    const canonBody = verifier.canonicalizeBodyRelaxed(rawBody);
    expect(canonBody).toBe('Hello,\r\n\r\nThis is a test message.\r\n');

    const dkimHeader =
      'v=1; a=rsa-sha256; c=relaxed/relaxed; d=eazzio.com; s=k1; ' +
      'h=from:to:subject:date; bh=47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=; ' +
      'b=MockSignatureBase64String==';

    const parsed = verifier.parseDkimHeader(dkimHeader);
    expect(parsed).not.toBeNull();
    expect(parsed?.domain).toBe('eazzio.com');
    expect(parsed?.selector).toBe('k1');
    expect(parsed?.algorithm).toBe('rsa-sha256');
    expect(parsed?.headers).toEqual(['from', 'to', 'subject', 'date']);
  });

  it('evaluates DMARC alignment between From domain and authenticated domains', async () => {
    const mockDns = async (name: string, type: string) => {
      if (name === '_dmarc.company.com' && type === 'TXT') {
        return ['v=DMARC1; p=reject; pct=100'];
      }
      return [];
    };

    const verifier = new InboundAuthVerifier({ dnsLookup: mockDns });

    // Both pass and aligned
    const alignedResult = await verifier.evaluateDmarc({
      fromDomain: 'company.com',
      spfResult: { status: 'pass' },
      spfDomain: 'company.com',
      dkimResult: { status: 'pass', signingDomain: 'company.com' },
      dkimDomain: 'company.com',
    });
    expect(alignedResult.dmarcResult).toBe('pass');
    expect(alignedResult.dmarcPolicy).toBe('reject');

    // SPF passed but misaligned, DKIM none -> fail with policy reject
    const misalignedResult = await verifier.evaluateDmarc({
      fromDomain: 'company.com',
      spfResult: { status: 'pass' },
      spfDomain: 'spoofed-domain.com',
      dkimResult: { status: 'none' },
    });
    expect(misalignedResult.dmarcResult).toBe('fail');
    expect(misalignedResult.dmarcPolicy).toBe('reject');
  });

  it('parses upstream Authentication-Results header when trusted', async () => {
    const verifier = new InboundAuthVerifier({ trustAuthenticationResultsHeader: true });
    const rawMime = Buffer.from(
      'From: ceo@verified.com\r\n' +
        'To: user@eazzio.local\r\n' +
        'Subject: Quarterly Review\r\n' +
        'Authentication-Results: mx.eazzio.com; spf=pass; dkim=pass; dmarc=pass\r\n' +
        '\r\n' +
        'Quarterly results are attached.\r\n',
    );

    const { authResults } = await verifier.verify({
      rawMime,
      envelopeFrom: 'ceo@verified.com',
      clientIp: '198.51.100.1',
    });

    expect(authResults.spf).toBe('pass');
    expect(authResults.dkim).toBe('pass');
    expect(authResults.dmarc).toBe('pass');
    expect(authResults.fromDomain).toBe('verified.com');
  });
});

describe('Inbound SMTP / STARTTLS Listener Server (createLmtpServer)', () => {
  it('announces STARTTLS and handles EHLO/QUIT protocol commands', async () => {
    // Generate dummy tls options or test flags
    const server = createLmtpServer({
      tlsOptions: {} as any, // Triggers STARTTLS announcement in EHLO
    });

    await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', () => resolve()));
    const address = server.address() as net.AddressInfo;
    const client = net.createConnection(address.port, '127.0.0.1');

    const responses: string[] = [];
    client.on('data', (d) => {
      responses.push(d.toString('utf-8'));
    });

    await new Promise<void>((resolve) => client.once('data', () => resolve()));
    expect(responses[0]).toContain('220');

    client.write('EHLO mail.sender.org\r\n');
    await new Promise((r) => setTimeout(r, 60));

    const ehloResp = responses.join('');
    expect(ehloResp).toContain('250-STARTTLS');
    expect(ehloResp).toContain('250-8BITMIME');

    client.write('QUIT\r\n');
    await new Promise((r) => setTimeout(r, 60));

    client.end();
    await new Promise<void>((resolve) => server.close(() => resolve()));
  });
});
