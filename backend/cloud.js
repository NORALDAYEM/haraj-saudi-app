'use strict';
// التخزين السحابي S3 المتوافق (iDrive e2): المفاتيح من صفحة المفاتيح أو من Render.
const crypto = require('crypto');

let cached = null;
let cachedFor = '';

function cloudConfig(keys) {
  const endpointRaw = (keys.get('e2.endpoint') || '').trim().replace(/\/+$/, '');
  const bucket = (keys.get('e2.bucket') || '').trim();
  const accessKeyId = (keys.get('e2.accessKeyId') || '').trim();
  const secretAccessKey = (keys.get('e2.secretAccessKey') || '').trim();
  if (!endpointRaw || !bucket || !accessKeyId || !secretAccessKey) return null;
  const endpoint = /^https?:\/\//i.test(endpointRaw) ? endpointRaw : `https://${endpointRaw}`;
  return { endpoint, bucket, accessKeyId, secretAccessKey, region: (keys.get('e2.region') || 'us-east-1').trim() };
}

/// يعيد مخزن الملفات السحابي الحالي أو null.
function createCloudProvider(keys) {
  return () => {
    const cfg = cloudConfig(keys);
    if (!cfg) return null;
    const sig = crypto.createHash('sha256').update(JSON.stringify(cfg)).digest('hex');
    if (cached && cachedFor === sig) return cached;
    const { S3Client, PutObjectCommand, GetObjectCommand, DeleteObjectCommand } = require('@aws-sdk/client-s3');
    const client = new S3Client({
      endpoint: cfg.endpoint,
      region: cfg.region,
      forcePathStyle: true,
      credentials: { accessKeyId: cfg.accessKeyId, secretAccessKey: cfg.secretAccessKey },
    });
    cached = {
      name: `e2:${cfg.bucket}`,
      async put(key, body, mime) {
        await client.send(new PutObjectCommand({ Bucket: cfg.bucket, Key: key, Body: body, ContentType: mime }));
      },
      async get(key, range) {
        try {
          const r = await client.send(new GetObjectCommand({ Bucket: cfg.bucket, Key: key, Range: range }));
          return { body: r.Body, contentLength: r.ContentLength, contentRange: r.ContentRange || null };
        } catch (e) {
          if (e && (e.name === 'NoSuchKey' || (e.$metadata && e.$metadata.httpStatusCode === 404))) return null;
          throw e;
        }
      },
      async del(key) {
        await client.send(new DeleteObjectCommand({ Bucket: cfg.bucket, Key: key }));
      },
    };
    cachedFor = sig;
    return cached;
  };
}

module.exports = { createCloudProvider, cloudConfig };
