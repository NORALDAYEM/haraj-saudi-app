'use strict';
// التخزين السحابي S3 المتوافق (iDrive e2): المفاتيح من صفحة المفاتيح أو من Render.
const crypto = require('crypto');

let cached = null;
let cachedFor = '';

function cloudConfig(keys) {
  const endpointRaw = (keys.get('e2.endpoint') || '').trim().replace(/\/+$/, '');
  const accessKeyId = (keys.get('e2.accessKeyId') || '').trim();
  const secretAccessKey = (keys.get('e2.secretAccessKey') || '').trim();
  if (!endpointRaw || !accessKeyId || !secretAccessKey) return null;
  const endpoint = /^https?:\/\//i.test(endpointRaw) ? endpointRaw : `https://${endpointRaw}`;
  // الـ Bucket اختياري: بدونه نستخدم اسماً ثابتاً مشتقاً من المفتاح ونُنشئه تلقائياً.
  let bucket = (keys.get('e2.bucket') || '').trim();
  const autoBucket = !bucket;
  if (autoBucket) {
    bucket = `haraj-media-${crypto.createHash('sha256').update(`${endpoint}|${accessKeyId}`).digest('hex').slice(0, 10)}`;
  }
  // المنطقة من الحقل، أو من عنوان مثل s3.us-west-4.idrivee2.com.
  const fromHost = /(?:^|\/\/|\.)s3\.([a-z0-9-]+)\./i.exec(endpoint);
  const region = (keys.get('e2.region') || (fromHost && fromHost[1]) || 'us-east-1').trim();
  return { endpoint, bucket, autoBucket, accessKeyId, secretAccessKey, region };
}

/// يعيد مخزن الملفات السحابي الحالي أو null.
function createCloudProvider(keys) {
  return () => {
    const cfg = cloudConfig(keys);
    if (!cfg) return null;
    const sig = crypto.createHash('sha256').update(JSON.stringify(cfg)).digest('hex');
    if (cached && cachedFor === sig) return cached;
    const {
      S3Client,
      PutObjectCommand,
      GetObjectCommand,
      DeleteObjectCommand,
      HeadBucketCommand,
      CreateBucketCommand,
      ListObjectsV2Command,
    } = require('@aws-sdk/client-s3');
    const client = new S3Client({
      endpoint: cfg.endpoint,
      region: cfg.region,
      forcePathStyle: true,
      credentials: { accessKeyId: cfg.accessKeyId, secretAccessKey: cfg.secretAccessKey },
    });
    const status = (e) => (e && e.$metadata && e.$metadata.httpStatusCode) || 0;
    // يتأكد مرة واحدة أن الـ Bucket موجود، وينشئه (خاصاً) إذا لم يكن.
    let ready = null;
    const ensureBucket = () => {
      if (!ready) {
        ready = (async () => {
          try {
            await client.send(new HeadBucketCommand({ Bucket: cfg.bucket }));
            return;
          } catch (e) {
            if (status(e) !== 404 && !(e && /NotFound|NoSuchBucket/.test(e.name || ''))) throw e;
          }
          try {
            await client.send(new CreateBucketCommand({ Bucket: cfg.bucket }));
          } catch (e) {
            if (e && /BucketAlreadyOwnedByYou/.test(e.name || '')) return;
            if (!(e && /LocationConstraint/i.test(`${e.name} ${e.message}`))) throw e;
            await client.send(
              new CreateBucketCommand({ Bucket: cfg.bucket, CreateBucketConfiguration: { LocationConstraint: cfg.region } }),
            );
          }
        })().catch((e) => {
          ready = null;
          throw e;
        });
      }
      return ready;
    };
    cached = {
      name: `e2:${cfg.bucket}`,
      bucket: cfg.bucket,
      autoBucket: cfg.autoBucket,
      ensureBucket,
      async put(key, body, mime) {
        await ensureBucket();
        await client.send(new PutObjectCommand({ Bucket: cfg.bucket, Key: key, Body: body, ContentType: mime }));
      },
      async list(prefix, max = 50) {
        await ensureBucket();
        const r = await client.send(new ListObjectsV2Command({ Bucket: cfg.bucket, Prefix: prefix, MaxKeys: max }));
        return (r.Contents || []).map((o) => ({ key: o.Key, size: o.Size || 0, at: o.LastModified ? new Date(o.LastModified).toISOString() : null }));
      },
      async getBuffer(key) {
        const obj = await this.get(key);
        if (!obj) return null;
        if (Buffer.isBuffer(obj.body)) return obj.body;
        const chunks = [];
        for await (const c of obj.body) chunks.push(Buffer.from(c));
        return Buffer.concat(chunks);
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
      /** رابط موقّع مؤقت لتنزيل الملف مباشرة من التخزين السحابي (دون المرور بالسيرفر). */
      async presign(key, { expiresIn = 6 * 3600, mime, cacheControl } = {}) {
        const { getSignedUrl } = require('@aws-sdk/s3-request-presigner');
        return getSignedUrl(
          client,
          new GetObjectCommand({
            Bucket: cfg.bucket,
            Key: key,
            ResponseContentType: mime || undefined,
            ResponseCacheControl: cacheControl || undefined,
          }),
          { expiresIn },
        );
      },
    };
    cachedFor = sig;
    return cached;
  };
}

module.exports = { createCloudProvider, cloudConfig };
