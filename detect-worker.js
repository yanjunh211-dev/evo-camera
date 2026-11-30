// 后台线程里跑 AI 识别，不阻塞取景画面
// 用普通 worker 加载 CommonJS 版本，因为 MediaPipe 加载 wasm 需要 importScripts
self.exports = {};
self.module = { exports: self.exports };
importScripts('./lib/vision_bundle_cjs.js');
const { FilesetResolver, FaceDetector, ObjectDetector } = self.exports;

let face = null, obj = null, frameNo = 0, lastTs = 0;
const IGNORE = new Set(['dining table', 'bed', 'couch', 'tv', 'refrigerator', 'oven', 'sink', 'toilet']);

async function init() {
  const base = new URL('./', self.location.href).href;
  const fs = await FilesetResolver.forVisionTasks(base + 'lib/wasm');
  face = await FaceDetector.createFromOptions(fs, {
    baseOptions: { modelAssetPath: base + 'models/blaze_face_short_range.tflite', delegate: 'CPU' },
    runningMode: 'VIDEO', minDetectionConfidence: 0.5,
  });
  postMessage({ type: 'ready', stage: 'face' });
  obj = await ObjectDetector.createFromOptions(fs, {
    baseOptions: { modelAssetPath: base + 'models/efficientdet_lite0.tflite', delegate: 'CPU' },
    runningMode: 'VIDEO', scoreThreshold: 0.35, maxResults: 5,
  });
  postMessage({ type: 'ready', stage: 'both' });
}

function run(bmp, lastKind) {
  const W = bmp.width, H = bmp.height;
  let ts = performance.now(); if (ts <= lastTs) ts = lastTs + 1; lastTs = ts;
  const norm = (bb) => ({ x: bb.originX / W, y: bb.originY / H, w: bb.width / W, h: bb.height / H });
  frameNo++;
  if (face) {
    const r = face.detectForVideo(bmp, ts);
    if (r.detections.length) {
      const b = r.detections.map((d) => norm(d.boundingBox)).sort((a, c) => c.w * c.h - a.w * a.h)[0];
      return { label: 'face', kind: 'face', ...b };
    }
  }
  // 物体检测比较重：上一帧是人脸时隔帧才跑，避免抖动的同时省电
  if (obj && (lastKind !== 'face' || frameNo % 3 === 0)) {
    const r = obj.detectForVideo(bmp, ts + 0.5);
    let best = null, bs = 0;
    for (const d of r.detections) {
      const c = d.categories[0]; if (!c || IGNORE.has(c.categoryName)) continue;
      const b = norm(d.boundingBox); const area = b.w * b.h; if (area > 0.85) continue;
      const dx = b.x + b.w / 2 - 0.5, dy = b.y + b.h / 2 - 0.5;
      const sc = c.score * Math.sqrt(area) * (1 - 0.6 * (dx * dx + dy * dy)) * (c.categoryName === 'person' ? 1.5 : 1);
      if (sc > bs) { bs = sc; best = { label: c.categoryName, kind: c.categoryName === 'person' ? 'person' : 'obj', ...b }; }
    }
    return best;
  }
  return undefined; // 本帧没跑物体检测，沿用上一次结果
}

self.onmessage = (e) => {
  const m = e.data;
  if (m.type === 'frame') {
    const t0 = performance.now();
    let res = null;
    try { res = run(m.bitmap, m.lastKind); } catch (err) { res = null; }
    m.bitmap.close();
    postMessage({ type: 'result', id: m.id, res, ms: performance.now() - t0 });
  }
};

init().catch((err) => postMessage({ type: 'error', message: String(err && err.message || err) }));
