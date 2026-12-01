import net from 'net';
import tls from 'tls';
import { InboundPipeline } from './application/inbound-pipeline.js';
import { InboundEnvelope } from './domain/envelope.js';
import {
  PostgresAdapter,
  PostgresDomainRepository,
  PostgresMailboxRepository,
  PostgresFolderRepository,
  PostgresMessageRepository,
  PostgresThreadRepository,
  PostgresFilterRepository,
  PostgresLabelRepository,
  MemoryStorageAdapter,
  S3StorageAdapter,
  EazzioStorage,
} from '@eazzio/infra-adapters';
import { RspamdScanner } from './security/rspamd-scanner.js';
import { ClamAVScanner } from './security/clamav-scanner.js';
import { InboundAuthVerifier } from './security/auth-verifier.js';

const PORT = Number(process.env.SMTP_PORT || process.env.LMTP_PORT || process.env.PORT || 2424);
const HOST = process.env.HOST || '0.0.0.0';
const DATABASE_URL =
  process.env.DATABASE_URL || 'postgresql://eazzio_user:eazzio_password@localhost:5432/eazzio_mail';
const RSPAMD_URL = process.env.RSPAMD_URL || 'http://localhost:11333';
const CLAMAV_HOST = process.env.CLAMAV_HOST || 'localhost';
const CLAMAV_PORT = Number(process.env.CLAMAV_PORT || 3310);

const S3_ENDPOINT = process.env.S3_ENDPOINT || process.env.MINIO_ENDPOINT;
const S3_BUCKET = process.env.S3_BUCKET || 'eazzio-mail-storage';
const S3_ACCESS_KEY = process.env.S3_ACCESS_KEY || process.env.MINIO_ACCESS_KEY;
const S3_SECRET_KEY = process.env.S3_SECRET_KEY || process.env.MINIO_SECRET_KEY;
const S3_REGION = process.env.S3_REGION || 'us-east-1';

let _defaultPipeline: InboundPipeline | null = null;
export function getDefaultPipeline(): InboundPipeline {
  if (!_defaultPipeline) {
    const db = new PostgresAdapter(DATABASE_URL);
    const domainRepo = new PostgresDomainRepository(db);
    const mailboxRepo = new PostgresMailboxRepository(db);
    const folderRepo = new PostgresFolderRepository(db);
    const messageRepo = new PostgresMessageRepository(db);
    const threadRepo = new PostgresThreadRepository(db);
    const filterRepo = new PostgresFilterRepository(db);
    const labelRepo = new PostgresLabelRepository(db);

    const storage: EazzioStorage =
      S3_ENDPOINT && S3_ACCESS_KEY && S3_SECRET_KEY
        ? new S3StorageAdapter({
            endpoint: S3_ENDPOINT,
            bucket: S3_BUCKET,
            accessKeyId: S3_ACCESS_KEY,
            secretAccessKey: S3_SECRET_KEY,
            region: S3_REGION,
            forcePathStyle: true,
          })
        : new MemoryStorageAdapter();

    const rspamdScanner = new RspamdScanner({ endpoint: RSPAMD_URL });
    const clamavScanner = new ClamAVScanner({ host: CLAMAV_HOST, port: CLAMAV_PORT });

    _defaultPipeline = new InboundPipeline(
      domainRepo,
      mailboxRepo,
      folderRepo,
      messageRepo,
      threadRepo,
      storage,
      rspamdScanner,
      clamavScanner,
      filterRepo,
      labelRepo,
    );
  }
  return _defaultPipeline;
}

const defaultAuthVerifier = new InboundAuthVerifier();

export interface InboundServerConfig {
  pipeline?: InboundPipeline;
  authVerifier?: InboundAuthVerifier;
  tlsOptions?: tls.TlsOptions;
}

export function createLmtpServer(configOrPipeline?: InboundPipeline | InboundServerConfig): net.Server {
  const config: InboundServerConfig =
    configOrPipeline instanceof InboundPipeline
      ? { pipeline: configOrPipeline }
      : configOrPipeline || {};

  const activePipeline = config.pipeline || (_defaultPipeline ?? new InboundPipeline());
  const activeAuthVerifier = config.authVerifier || defaultAuthVerifier;
  const tlsOptions = config.tlsOptions;

  const server = net.createServer((rawSocket) => {
    let currentSocket: net.Socket | tls.TLSSocket = rawSocket;
    const clientIp = rawSocket.remoteAddress || '127.0.0.1';
    let isEncrypted = rawSocket instanceof tls.TLSSocket;

    rawSocket.write('220 eazzio-mail-inbound SMTP/STARTTLS Service Ready\r\n');

    let state: 'INIT' | 'MAIL_FROM' | 'RCPT_TO' | 'DATA' = 'INIT';
    let envelopeFrom = '';
    const envelopeTo: string[] = [];
    let heloDomain = '';
    let dataBuffer = Buffer.alloc(0);
    let lineBuffer = '';

    const attachSocketListeners = (sock: net.Socket | tls.TLSSocket) => {
      sock.on('data', async (chunk) => {
        const bufChunk = typeof chunk === 'string' ? Buffer.from(chunk, 'utf-8') : chunk;

        if (state === 'DATA') {
          dataBuffer = Buffer.concat([dataBuffer, bufChunk]);
          const dataStr = dataBuffer.toString('binary');
          const endIdx = dataStr.indexOf('\r\n.\r\n');
          const altEndIdx = dataStr.indexOf('\n.\n');

          if (endIdx !== -1 || altEndIdx !== -1) {
            const splitIdx = endIdx !== -1 ? endIdx : altEndIdx;
            const rawMimeContent = dataBuffer.subarray(0, splitIdx);
            // Dot-unstuffing per RFC 5321
            const unDotStuffed = rawMimeContent.toString('utf-8').replace(/\r?\n\.\./g, '\r\n.');
            const rawMime = Buffer.from(unDotStuffed, 'utf-8');

            try {
              const envelope = new InboundEnvelope({
                envelopeFrom: envelopeFrom || 'unknown@eazzio.local',
                envelopeTo: envelopeTo.length > 0 ? envelopeTo : ['unknown@eazzio.local'],
                clientIp,
                sizeBytes: rawMime.length,
              });

              // Automated SPF, DKIM, DMARC verification
              const { authResults, dmarcPolicy } = await activeAuthVerifier.verify({
                rawMime,
                envelopeFrom,
                clientIp,
                heloDomain,
              });

              const result = await activePipeline.process({
                envelope,
                rawMime,
                authResults,
                domainDmarcPolicy: dmarcPolicy,
              });

              if (result.status === 'REJECTED') {
                for (let i = 0; i < envelopeTo.length; i++) {
                  sock.write('550 5.7.1 Message rejected by security policy\r\n');
                }
              } else {
                for (let i = 0; i < envelopeTo.length; i++) {
                  sock.write(
                    `250 2.1.5 <${envelopeTo[i]}> Message accepted (${result.messageId})\r\n`,
                  );
                }
              }
            } catch (err: unknown) {
              console.error('Inbound pipeline processing error:', err);
              sock.write('451 4.3.0 Internal processing error\r\n');
            }

            // Reset for next message in same connection
            state = 'INIT';
            envelopeFrom = '';
            envelopeTo.length = 0;
            dataBuffer = Buffer.alloc(0);
          }
          return;
        }

        lineBuffer += chunk.toString('utf-8');
        let lineEnd: number;

        while (
          (lineEnd = lineBuffer.indexOf('\r\n')) !== -1 ||
          (lineEnd = lineBuffer.indexOf('\n')) !== -1
        ) {
          const line = lineBuffer.substring(0, lineEnd).trim();
          lineBuffer = lineBuffer.substring(lineEnd + (lineBuffer.charAt(lineEnd) === '\r' ? 2 : 1));

          if (!line) continue;
          const upper = line.toUpperCase();

          if (upper.startsWith('LHLO') || upper.startsWith('EHLO') || upper.startsWith('HELO')) {
            const parts = line.split(/\s+/);
            heloDomain = parts.length > 1 ? parts[1]! : '';

            let ehloResponse = '250-eazzio-inbound\r\n250-8BITMIME\r\n250-PIPELINING\r\n';
            if (tlsOptions && !isEncrypted) {
              ehloResponse += '250-STARTTLS\r\n';
            }
            ehloResponse += '250 OK\r\n';
            sock.write(ehloResponse);
            state = 'INIT';
          } else if (upper === 'STARTTLS') {
            if (isEncrypted) {
              sock.write('503 5.5.1 TLS already negotiated\r\n');
            } else if (!tlsOptions) {
              sock.write('454 4.7.0 TLS not supported\r\n');
            } else {
              sock.write('220 2.0.0 Ready to start TLS\r\n');
              sock.removeAllListeners('data');

              const tlsSocket = new tls.TLSSocket(rawSocket, {
                isServer: true,
                ...tlsOptions,
              });

              isEncrypted = true;
              currentSocket = tlsSocket;
              attachSocketListeners(tlsSocket);
            }
          } else if (upper.startsWith('MAIL FROM:')) {
            const match = line.match(/MAIL FROM:\s*<([^>]*)>/i) || line.match(/MAIL FROM:\s*(\S+)/i);
            envelopeFrom = match ? match[1]! : '';
            state = 'MAIL_FROM';
            sock.write('250 2.1.0 Sender OK\r\n');
          } else if (upper.startsWith('RCPT TO:')) {
            const match = line.match(/RCPT TO:\s*<([^>]*)>/i) || line.match(/RCPT TO:\s*(\S+)/i);
            if (match) {
              envelopeTo.push(match[1]!);
              state = 'RCPT_TO';
              sock.write('250 2.1.5 Recipient OK\r\n');
            } else {
              sock.write('501 5.5.2 Syntax error in recipient\r\n');
            }
          } else if (upper === 'DATA') {
            if (envelopeTo.length === 0) {
              sock.write('503 5.5.1 Error: need RCPT command\r\n');
            } else {
              state = 'DATA';
              dataBuffer = Buffer.alloc(0);
              sock.write('354 Start mail input; end with <CRLF>.<CRLF>\r\n');
            }
          } else if (upper === 'RSET') {
            state = 'INIT';
            envelopeFrom = '';
            envelopeTo.length = 0;
            dataBuffer = Buffer.alloc(0);
            sock.write('250 2.0.0 Reset state OK\r\n');
          } else if (upper === 'NOOP') {
            sock.write('250 2.0.0 OK\r\n');
          } else if (upper === 'QUIT') {
            sock.write('221 2.0.0 Bye\r\n');
            sock.end();
          } else {
            sock.write('502 5.5.2 Command not recognized\r\n');
          }
        }
      });

      sock.on('error', (err) => {
        console.warn('Inbound socket warning:', err.message);
      });
    };

    attachSocketListeners(currentSocket);
  });

  return server;
}

const isDirectRun =
  process.env.RUN_INBOUND_SERVER === 'true' ||
  (typeof process.argv[1] === 'string' &&
    (process.argv[1].endsWith('server.js') || process.argv[1].endsWith('server.ts')));

if (isDirectRun && process.env.NODE_ENV !== 'test' && !process.env.VITEST) {
  const server = createLmtpServer();
  server.listen(PORT, HOST, () => {
    console.log(`🚀 Eazzio Mail Inbound Daemon listening on ${HOST}:${PORT} (SMTP/STARTTLS/LMTP)`);
  });
}
