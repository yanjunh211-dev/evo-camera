// 后台线程里跑 AI 识别，不阻塞取景画面
// 用普通 worker 加载 CommonJS 版本，因为 MediaPipe 加载 wasm 需要 importScripts
self.exports = {};
self.module = { exports: self.exports };
importScripts('./lib/vision_bundle_cjs.js');
const { FilesetResolver, FaceDetector, ObjectDetector } = self.exports;

let face = null, obj = null, frameNo = 0, lastTs = 0;
const IGNORE = new Set(['dining table', 'bed', 'couch', 'tv', 'refrigerator', 'oven', 'sink', 'toilet', 'traffic light']);

async function init() {
  const base = new URL('./', self.location.href).href;
  const fs = await FilesetResolver.forVisionTasks(base + 'lib/wasm');
  face = await FaceDetector.createFromOptions(fs, {
    baseOptions: { modelAssetPath: base + 'models/blaze_face_short_range.tflite', delegate: 'CPU' },
    runningMode: 'VIDEO', minDetectionConfidence: 0.6,
  });
  postMessage({ type: 'ready', stage: 'face' });
  try {
    obj = await ObjectDetector.createFromOptions(fs, {
      baseOptions: { modelAssetPath: base + 'models/efficientdet_lite2.tflite', delegate: 'CPU' },
      runningMode: 'VIDEO', scoreThreshold: 0.4, maxResults: 8,
    });
    postMessage({ type: 'ready', stage: 'both' });
  } catch (err) {
    // 物体模型加载失败时，人脸识别照样能用
    obj = null; postMessage({ type: 'ready', stage: 'faceOnly' });
  }
}

// 返回所有候选：faces 每帧都有；objs 为 undefined 表示这一帧没跑物体检测
function run(bmp, hasFace) {
  const W = bmp.width, H = bmp.height;
  let ts = performance.now(); if (ts <= lastTs) ts = lastTs + 1; lastTs = ts;
  const norm = (bb) => ({ x: bb.originX / W, y: bb.originY / H, w: bb.width / W, h: bb.height / H });
  frameNo++;
  const out = { faces: [], objs: undefined };
  if (face) {
    for (const d of face.detectForVideo(bmp, ts).detections) out.faces.push({ ...norm(d.boundingBox), label: 'face', kind: 'face', score: d.categories[0]?.score ?? 0.8 });
  }
  // 画面里有人脸时，物体检测隔帧跑，省电
  if (obj && (!hasFace || frameNo % 3 === 0)) {
    out.objs = [];
    for (const d of obj.detectForVideo(bmp, ts + 0.5).detections) {
      const c = d.categories[0]; if (!c || IGNORE.has(c.categoryName)) continue;
      const b = norm(d.boundingBox); if (b.w * b.h > 0.9) continue;
      out.objs.push({ ...b, label: c.categoryName, kind: c.categoryName === 'person' ? 'person' : 'obj', score: c.score });
    }
  }
  return out;
}

self.onmessage = async (e) => {
  const m = e.data;
  if (m.type === 'frame') {
    const t0 = performance.now();
    let res = null, bmp = m.bitmap, vfErr = false;
    try {
      // 主线程直接传相机原始画面（VideoFrame），在这里裁剪缩小，主线程就不用做这一步了
      if (!bmp && m.vframe) { const c = m.crop; try { bmp = await createImageBitmap(m.vframe, c.x, c.y, c.w, c.h, { resizeWidth: m.size.w, resizeHeight: m.size.h, resizeQuality: 'low' }); } catch (err) { vfErr = true; throw err; } }
      res = run(bmp, m.hasFace);
    } catch (err) { res = null; }
    try { if (m.vframe) m.vframe.close(); if (bmp) bmp.close(); } catch (err) {}
    postMessage({ type: 'result', id: m.id, res, ms: performance.now() - t0, vfErr });
  }
};

init().catch((err) => postMessage({ type: 'error', message: String(err && err.message || err) }));
