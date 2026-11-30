// evo相机 网页版 v0.1
// 取景：getUserMedia -> WebGL 滤镜 -> 画布
// AI 构图：MediaPipe 人脸 / 物体检测（失败时用简易显著性检测），水平仪用加速度计
const $ = (id) => document.getElementById(id);

// ---------- 中英文 ----------
const I18N = {
  zh: {
    brand: '相机', intro: '实时识别画面主体，告诉你镜头往哪边移，构图到位就变绿。拍完还会自动扶正、裁剪出一张 AI 构图版。',
    open: '打开相机', modesLabel: 'AI 构图模式', modeAuto: 'AI 自动', modeThirds: '三分法', modeCenter: '居中', modeOff: '关',
    flip: '切换前后摄像头', filtersLabel: '滤镜', lastPhoto: '查看上一张', shoot: '拍照', autoShoot: '构图到位自动拍', adjust: '参数调节', done: '完成',
    sectCompose: '构图', optGrid: '三分线网格', optLevel: '水平仪', optCrop: '拍后 AI 裁剪', optCropSub: '按构图规则自动扶正、裁剪出第二张',
    optFlip: '水平方向反转', optFlipSub: '如果扶正后反而更歪，打开这个', sectApp: '外观', theme: '主题', light: '浅色', dark: '深色', language: '语言',
    back: '返回拍摄', original: '原图', aiVersion: 'AI 构图', saveThis: '保存这张', saveBoth: '两张都保存',
    exposure: '曝光', contrast: '对比', saturation: '饱和', temp: '色温', tint: '色调', fade: '褪色', grain: '颗粒', vignette: '暗角',
    p0: '原片', p1: '暖阳', p2: '青橙', p3: '雾灰', p4: '胶片', p5: '冷蓝', p6: '墨白', p7: '浓郁',
    starting: '正在启动…', engLoading: '识别：加载中', engine: '识别：', engFace: 'AI 人脸', engFaceLoading: 'AI 人脸（物体模型加载中）', engBoth: 'AI 人脸+物体', engSal: '简易显著性',
    searching: '寻找主体中…', level: '水平 ✓', tilted: (d) => `倾斜 ${d}°`, aligned: '构图到位 ✓', straighten: (d) => `扶正手机（${d}°）`,
    move: (parts) => '镜头' + parts.join('、') + '移一点', right: '向右', left: '向左', down: '向下', up: '向上', closer: '，再靠近些',
    ruleCenter: '居中', ruleBig: '主体很大，居中', ruleFace: '人脸放上三分点', rulePerson: '人物靠三分线', ruleThirds: '三分点', pts: '分',
    face: '人脸', subject: '主体', autoOn: '到位自动拍', longPress: '长按图片也可以存到相册',
    cropTilt: (d) => `扶正 ${d}°`, cropPlace: (r) => `主体放到${r}`, cropNone: '没有识别到主体，也不需要扶正',
    cantSave: '这个浏览器不能直接保存，请长按图片选择“存储到照片”', flipFail: '切换失败：',
    needHttps: '需要用 Safari 打开 https 网址才能使用相机', noPerm: '没有相机权限。请在 设置 > Safari > 相机 里允许，然后刷新。', openFail: '打开相机失败：',
    labels: { person: '人', cat: '猫', dog: '狗', bird: '鸟', car: '车', bicycle: '自行车', cup: '杯子', bottle: '瓶子', 'potted plant': '植物', chair: '椅子', laptop: '电脑', 'cell phone': '手机', book: '书', clock: '钟', vase: '花瓶', bench: '长椅', boat: '船', horse: '马', 'teddy bear': '玩偶', bowl: '碗', cake: '蛋糕', pizza: '披萨' },
  },
  en: {
    brand: ' Camera', intro: 'Finds the subject in real time, tells you which way to move, and turns green when the framing is right. After each shot it also saves a straightened, AI-cropped version.',
    open: 'Open camera', modesLabel: 'AI framing mode', modeAuto: 'AI auto', modeThirds: 'Thirds', modeCenter: 'Center', modeOff: 'Off',
    flip: 'Switch camera', filtersLabel: 'Filters', lastPhoto: 'Last photo', shoot: 'Take photo', autoShoot: 'Shoot when framed', adjust: 'Adjust', done: 'Done',
    sectCompose: 'FRAMING', optGrid: 'Thirds grid', optLevel: 'Level', optCrop: 'AI crop after shot', optCropSub: 'Saves a second, straightened and reframed copy',
    optFlip: 'Reverse level direction', optFlipSub: 'Turn on if straightening makes it worse', sectApp: 'APPEARANCE', theme: 'Theme', light: 'Light', dark: 'Dark', language: 'Language',
    back: 'Back', original: 'Original', aiVersion: 'AI framed', saveThis: 'Save this one', saveBoth: 'Save both',
    exposure: 'Exposure', contrast: 'Contrast', saturation: 'Saturation', temp: 'Warmth', tint: 'Tint', fade: 'Fade', grain: 'Grain', vignette: 'Vignette',
    p0: 'Natural', p1: 'Sunny', p2: 'Teal', p3: 'Haze', p4: 'Film', p5: 'Cool', p6: 'Mono', p7: 'Vivid',
    starting: 'Starting…', engLoading: 'Detection: loading', engine: 'Detection: ', engFace: 'AI faces', engFaceLoading: 'AI faces (objects loading)', engBoth: 'AI faces + objects', engSal: 'basic saliency',
    searching: 'Looking for a subject…', level: 'Level ✓', tilted: (d) => `Tilted ${d}°`, aligned: 'Framed ✓', straighten: (d) => `Straighten (${d}°)`,
    move: (parts) => 'Move ' + parts.join(' and ') + ' a bit', right: 'right', left: 'left', down: 'down', up: 'up', closer: ', get closer',
    ruleCenter: 'center', ruleBig: 'large subject, center', ruleFace: 'face on upper third', rulePerson: 'person on a third', ruleThirds: 'thirds point', pts: ' pts',
    face: 'face', subject: 'subject', autoOn: 'Auto shoot on', longPress: 'You can also long-press the image to save it',
    cropTilt: (d) => `straightened ${d}°`, cropPlace: (r) => `subject moved to ${r}`, cropNone: 'No subject found and already level',
    cantSave: 'This browser can’t save directly. Long-press the image and choose “Save to Photos”.', flipFail: 'Couldn’t switch: ',
    needHttps: 'Open the https link in Safari to use the camera', noPerm: 'No camera permission. Allow it in Settings > Safari > Camera, then reload.', openFail: 'Couldn’t open the camera: ',
    labels: {},
  },
};
let lang = (() => { try { const v = localStorage.getItem('evo.lang'); if (v) return v; } catch (e) {} return (navigator.language || 'zh').startsWith('zh') ? 'zh' : 'en'; })();
const t = (k, ...a) => { const v = I18N[lang][k] ?? I18N.zh[k]; return typeof v === 'function' ? v(...a) : v; };
let engineKey = 'engLoading';
function applyLang() {
  document.documentElement.lang = lang === 'en' ? 'en' : 'zh-CN';
  document.querySelectorAll('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
  document.querySelectorAll('[data-i18n-label]').forEach((el) => el.setAttribute('aria-label', t(el.dataset.i18nLabel)));
  document.querySelectorAll('#filters button').forEach((b, i) => { b.lastChild.textContent = t('p' + i); });
  document.querySelectorAll('#sliders label').forEach((l, i) => { l.textContent = t(PARAMS[i].key); });
  $('autolab').textContent = state.autoShoot ? t('autoOn') : '';
  $('engine').textContent = t('engine') + t(engineKey);
  document.title = lang === 'en' ? 'evo Camera' : 'evo相机';
  syncSegs();
}
function curTheme() { const th = document.documentElement.dataset.theme; if (th) return th; return matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'; }
function syncSegs() {
  document.querySelectorAll('[data-seg]').forEach((seg) => {
    const v = seg.dataset.seg === 'lang' ? lang : curTheme();
    seg.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.v === v)));
  });
  const meta = document.querySelector('meta[name=theme-color]'); if (meta) meta.content = curTheme() === 'dark' ? '#262624' : '#faf9f5';
}
function setPref(kind, v) {
  if (kind === 'lang') lang = v; else document.documentElement.dataset.theme = v;
  try { localStorage.setItem('evo.' + kind, v); } catch (e) {}
  applyLang();
}

// ---------- 滤镜 ----------
const PARAMS = [
  { key: 'exposure', label: '曝光', min: -2, max: 2, step: 0.05, def: 0 },
  { key: 'contrast', label: '对比', min: 0.5, max: 1.6, step: 0.01, def: 1 },
  { key: 'saturation', label: '饱和', min: 0, max: 2, step: 0.01, def: 1 },
  { key: 'temp', label: '色温', min: -1, max: 1, step: 0.01, def: 0 },
  { key: 'tint', label: '色调', min: -1, max: 1, step: 0.01, def: 0 },
  { key: 'fade', label: '褪色', min: 0, max: 1, step: 0.01, def: 0 },
  { key: 'grain', label: '颗粒', min: 0, max: 1, step: 0.01, def: 0 },
  { key: 'vignette', label: '暗角', min: 0, max: 1, step: 0.01, def: 0 },
];
const PRESETS = [
  { name: '原片', p: {} },
  { name: '暖阳', p: { exposure: 0.1, contrast: 1.05, saturation: 1.1, temp: 0.45, fade: 0.1, vignette: 0.25 } },
  { name: '青橙', p: { contrast: 1.12, saturation: 1.15, temp: 0.15, tint: -0.25, vignette: 0.2 } },
  { name: '雾灰', p: { exposure: 0.15, contrast: 0.85, saturation: 0.7, fade: 0.55, temp: -0.05 } },
  { name: '胶片', p: { contrast: 1.08, saturation: 0.9, temp: 0.25, tint: 0.1, fade: 0.3, grain: 0.45, vignette: 0.35 } },
  { name: '冷蓝', p: { exposure: -0.05, contrast: 1.05, saturation: 0.95, temp: -0.5, vignette: 0.2 } },
  { name: '墨白', p: { contrast: 1.3, saturation: 0, grain: 0.3, vignette: 0.3 } },
  { name: '浓郁', p: { contrast: 1.15, saturation: 1.45, vignette: 0.15 } },
];
const state = {
  params: Object.fromEntries(PARAMS.map((p) => [p.key, p.def])),
  preset: 0,
  mode: 'auto',
  autoShoot: false,
  facing: 'environment',
  grid: true, level: true, crop: true, flipLevel: false,
};

const VS = `attribute vec2 p; varying vec2 uv; uniform float mirror;
void main(){ uv = vec2(mirror > 0.5 ? 1.0 - (p.x*0.5+0.5) : p.x*0.5+0.5, 0.5 - p.y*0.5); gl_Position = vec4(p,0.,1.); }`;
const FS = `precision highp float; varying vec2 uv; uniform sampler2D tex;
uniform float exposure, contrast, saturation, temp, tint, fade, grain, vignette, seed; uniform vec2 res;
float hash(vec2 q){ return fract(sin(dot(q, vec2(12.9898,78.233)) + seed) * 43758.5453); }
void main(){
  vec3 c = texture2D(tex, uv).rgb;
  c *= pow(2.0, exposure);
  c.r += temp * 0.08; c.b -= temp * 0.08; c.g += tint * 0.05;
  c = (c - 0.5) * contrast + 0.5;
  float l = dot(c, vec3(0.299, 0.587, 0.114));
  c = mix(vec3(l), c, saturation);
  c = c * (1.0 - fade * 0.22) + fade * 0.1;
  vec2 d = uv - 0.5; d.x *= res.x / res.y;
  float v = smoothstep(0.85, 0.25, length(d) / max(1.0, res.x / res.y) * 1.25);
  c *= mix(1.0, v, vignette);
  vec2 g = floor(uv * res / max(1.0, res.y / 1400.0));
  c += (hash(g) - 0.5) * grain * 0.16;
  gl_FragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}`;

function makeGL(canvas, preserve) {
  const gl = canvas.getContext('webgl', { preserveDrawingBuffer: !!preserve, premultipliedAlpha: false, antialias: false });
  if (!gl) throw new Error('WebGL unavailable');
  const sh = (ty, s) => { const o = gl.createShader(ty); gl.shaderSource(o, s); gl.compileShader(o); if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(o)); return o; };
  const prog = gl.createProgram();
  gl.attachShader(prog, sh(gl.VERTEX_SHADER, VS)); gl.attachShader(prog, sh(gl.FRAGMENT_SHADER, FS));
  gl.linkProgram(prog); gl.useProgram(prog);
  const buf = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const loc = gl.getAttribLocation(prog, 'p'); gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
  const tex = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, tex);
  for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  const u = {}; for (const n of ['exposure', 'contrast', 'saturation', 'temp', 'tint', 'fade', 'grain', 'vignette', 'seed', 'res', 'mirror']) u[n] = gl.getUniformLocation(prog, n);
  return {
    canvas, draw(src, w, h, mirror) {
      gl.viewport(0, 0, canvas.width, canvas.height);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, src);
      for (const p of PARAMS) gl.uniform1f(u[p.key], state.params[p.key]);
      gl.uniform1f(u.seed, (performance.now() % 1000) / 100);
      gl.uniform2f(u.res, w, h); gl.uniform1f(u.mirror, mirror ? 1 : 0);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    },
  };
}

// ---------- 相机 ----------
const video = document.createElement('video');
video.setAttribute('playsinline', ''); video.muted = true; video.autoplay = true;
let stream = null, view = null;
async function openCamera() {
  if (stream) stream.getTracks().forEach((t) => t.stop());
  stream = await navigator.mediaDevices.getUserMedia({
    audio: false,
    video: { facingMode: state.facing, width: { ideal: 1920 }, height: { ideal: 1920 } },
  });
  video.srcObject = stream;
  await video.play();
  await new Promise((r) => (video.videoWidth ? r() : video.addEventListener('loadedmetadata', r, { once: true })));
  layout();
}

// 取景画布按视频比例完整显示（所见即所拍）
const stage = $('stage'), viewCv = $('view'), ov = $('overlay'), octx = ov.getContext('2d');
let box = { x: 0, y: 0, w: 1, h: 1 };
function layout() {
  const vw = video.videoWidth || 3, vh = video.videoHeight || 4;
  const sw = stage.clientWidth, sh = stage.clientHeight;
  const s = Math.min(sw / vw, sh / vh);
  box = { w: vw * s, h: vh * s }; box.x = (sw - box.w) / 2; box.y = (sh - box.h) / 2;
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  for (const c of [viewCv, ov]) {
    Object.assign(c.style, { left: box.x + 'px', top: box.y + 'px', width: box.w + 'px', height: box.h + 'px' });
    // 取景画面不需要超过 1.5 倍像素，也不超过相机本身的分辨率
    const d = c === viewCv ? Math.min(1.5, dpr, vw / box.w) : dpr;
    c.width = Math.round(box.w * d); c.height = Math.round(box.h * d);
  }
}
addEventListener('resize', () => setTimeout(layout, 100));

// ---------- 水平仪 ----------
let tilt = null; // 偏离水平的角度（度），null 表示不可用
function onMotion(e) {
  const g = e.accelerationIncludingGravity; if (!g || g.x == null) return;
  if (Math.abs(g.z) > 8.6) { tilt = null; return; } // 手机平放时水平仪没有意义
  const a = Math.atan2(g.x, g.y) * 180 / Math.PI;
  let dev = a - Math.round(a / 90) * 90;
  tilt = tilt == null ? dev : tilt * 0.8 + dev * 0.2;
}
async function enableMotion() {
  try {
    if (typeof DeviceMotionEvent !== 'undefined' && typeof DeviceMotionEvent.requestPermission === 'function') {
      const r = await DeviceMotionEvent.requestPermission(); if (r !== 'granted') return;
    }
    addEventListener('devicemotion', onMotion);
  } catch (e) { /* 拒绝或不支持时不显示水平仪 */ }
}

// ---------- 主体识别 ----------
// AI 模型在后台线程（detect-worker.js）里跑；主线程只负责把缩小的画面送过去
let worker = null, workerReady = false, workerBusy = false, detInterval = 120, lastSent = 0, frameId = 0;
let aiRaw = null; // worker 最近一次的识别结果（视频归一化坐标，未镜像）
const detCv = document.createElement('canvas');
const detCtx = detCv.getContext('2d');
function loadModels() {
  try {
    worker = new Worker('./detect-worker.js');
  } catch (e) { engineKey = 'engSal'; $('engine').textContent = t('engine') + t(engineKey); return; }
  worker.onmessage = (e) => {
    const m = e.data;
    if (m.type === 'ready') {
      workerReady = true; engineKey = m.stage === 'face' ? 'engFaceLoading' : 'engBoth';
      $('engine').textContent = t('engine') + t(engineKey);
      if (m.stage === 'face') engineKey = 'engFace';
    } else if (m.type === 'result') {
      workerBusy = false;
      if (m.res !== undefined) aiRaw = m.res;
      detInterval = Math.min(400, Math.max(100, m.ms * 1.3)); // 手机忙时自动放慢识别频率
    } else if (m.type === 'error') {
      console.warn('AI 模型加载失败，改用简易识别', m.message);
      worker.terminate(); worker = null; workerReady = false;
      if (engineKey !== 'engFace') engineKey = 'engSal';
      $('engine').textContent = t('engine') + t(engineKey);
    }
  };
  worker.onerror = (e) => { console.warn(e.message); worker = null; workerReady = false; engineKey = 'engSal'; $('engine').textContent = t('engine') + t(engineKey); };
}
async function sendFrame(ts) {
  if (!worker || !workerReady || workerBusy || ts - lastSent < detInterval) return;
  const vw = video.videoWidth, vh = video.videoHeight; if (!vw) return;
  lastSent = ts; workerBusy = true;
  try {
    const k = 448 / Math.max(vw, vh);
    const w = Math.round(vw * k), h = Math.round(vh * k);
    if (detCv.width !== w || detCv.height !== h) { detCv.width = w; detCv.height = h; }
    detCtx.drawImage(video, 0, 0, w, h);
    const bitmap = await createImageBitmap(detCv);
    worker.postMessage({ type: 'frame', id: ++frameId, bitmap, lastKind: aiRaw && aiRaw.kind }, [bitmap]);
  } catch (e) { workerBusy = false; }
}

const labelName = (k) => (lang === 'zh' ? (I18N.zh.labels[k] || (k === 'face' ? '人脸' : k === 'subject' ? '主体' : k)) : k);
const COL = { accent: '#e07a52', ok: '#4fd17f' }; // 画在照片上的颜色，两种主题下都清楚
const IGNORE = new Set(['dining table', 'bed', 'couch', 'tv', 'refrigerator', 'oven', 'sink', 'toilet']);
const salCv = document.createElement('canvas'); salCv.width = 48; salCv.height = 48;
const salCtx = salCv.getContext('2d', { willReadFrequently: true });

function saliency() {
  // 颜色与平均色差异越大越显著，叠加中心权重；取最显著 12% 像素的范围
  const W = 48, H = Math.max(16, Math.round(48 * video.videoHeight / video.videoWidth));
  salCv.height = H; salCtx.drawImage(video, 0, 0, W, H);
  const d = salCtx.getImageData(0, 0, W, H).data; const n = W * H;
  let mr = 0, mg = 0, mb = 0; for (let i = 0; i < n; i++) { mr += d[i * 4]; mg += d[i * 4 + 1]; mb += d[i * 4 + 2]; }
  mr /= n; mg /= n; mb /= n;
  const s = new Float32Array(n);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x, r = d[i * 4] - mr, g = d[i * 4 + 1] - mg, b = d[i * 4 + 2] - mb;
    const cx = x / W - 0.5, cy = y / H - 0.5;
    s[i] = Math.sqrt(r * r + g * g + b * b) * (1 - 0.8 * (cx * cx + cy * cy));
  }
  const sorted = Array.from(s).sort((a, b) => b - a); const th = sorted[Math.floor(n * 0.12)];
  if (sorted[0] < 30) return null; // 画面太平，没有明显主体
  let sx = 0, sy = 0, sw = 0, x0 = W, x1 = 0, y0 = H, y1 = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const v = s[y * W + x]; if (v < th) continue;
    sx += x * v; sy += y * v; sw += v; x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
  }
  if (!sw) return null;
  const cx = sx / sw / W, cy = sy / sw / H;
  return { cx, cy, w: (x1 - x0 + 1) / W, h: (y1 - y0 + 1) / H, label: 'subject', kind: 'sal' };
}

let lastSal = 0, salCache = null;
function detect(ts) {
  if (aiRaw) {
    const b = { ...aiRaw };
    if (state.facing === 'user') b.x = 1 - b.x - b.w;
    return { cx: b.x + b.w / 2, cy: b.y + b.h / 2, w: b.w, h: b.h, label: b.label, kind: b.kind, box: { x: b.x, y: b.y, w: b.w, h: b.h } };
  }
  // 没有 AI 结果时用简易显著性检测（很轻，但也限制频率）
  if (ts - lastSal > 200) {
    lastSal = ts; salCache = saliency();
    if (salCache) salCache.box = { x: salCache.cx - salCache.w / 2, y: salCache.cy - salCache.h / 2, w: salCache.w, h: salCache.h };
  }
  return salCache;
}

// ---------- 构图规则 ----------
const THIRDS = [[1 / 3, 1 / 3], [2 / 3, 1 / 3], [1 / 3, 2 / 3], [2 / 3, 2 / 3]];
function chooseTarget(sub, mode) {
  if (!sub) return null;
  if (mode === 'center') return { x: 0.5, y: 0.5, rule: 'ruleCenter' };
  if (mode === 'auto') {
    if (sub.w > 0.55 || sub.h > 0.7) return { x: 0.5, y: 0.5, rule: 'ruleBig' };
    if (sub.kind === 'face') return { x: sub.cx < 0.5 ? 1 / 3 : 2 / 3, y: 1 / 3, rule: 'ruleFace' };
    if (sub.kind === 'person') { const y = Math.min(0.5, Math.max(1 / 3, 0.5 - (sub.h - 0.3) * 0.3)); return { x: sub.cx < 0.5 ? 1 / 3 : 2 / 3, y, rule: 'rulePerson' }; }
  }
  let best = THIRDS[0], bd = 9;
  for (const t of THIRDS) { const d = (t[0] - sub.cx) ** 2 + (t[1] - sub.cy) ** 2; if (d < bd) { bd = d; best = t; } }
  return { x: best[0], y: best[1], rule: 'ruleThirds' };
}

// ---------- 主循环 ----------
let subject = null, target = null, lastDet = 0, alignedSince = 0, lastShot = 0, aligned = false;
function smooth(prev, next) {
  if (!next) return null; if (!prev || prev.label !== next.label) return next;
  const k = 0.45, o = { ...next };
  for (const key of ['cx', 'cy', 'w', 'h']) o[key] = prev[key] + (next[key] - prev[key]) * k;
  o.box = { x: o.cx - o.w / 2, y: o.cy - o.h / 2, w: o.w, h: o.h };
  return o;
}
let missCount = 0;
const hasRVFC = 'requestVideoFrameCallback' in HTMLVideoElement.prototype;
let newVideoFrame = true;
function onVideoFrame() { newVideoFrame = true; video.requestVideoFrameCallback(onVideoFrame); }
if (hasRVFC) video.requestVideoFrameCallback(onVideoFrame);
function frame(ts) {
  requestAnimationFrame(frame);
  if (!video.videoWidth) return;
  // 只在有新的相机画面时才重新渲染，省电也更流畅
  if (viewCv.width && view && (newVideoFrame || !hasRVFC)) { newVideoFrame = false; view.draw(video, video.videoWidth, video.videoHeight, state.facing === 'user'); }
  if (state.mode !== 'off') sendFrame(ts);
  if (state.mode !== 'off' && ts - lastDet > 60) {
    lastDet = ts; const s = detect(ts);
    if (s) { missCount = 0; subject = smooth(subject, s); } else if (++missCount > 5) subject = null;
    target = chooseTarget(subject, state.mode);
  }
  if (state.mode === 'off') { subject = null; target = null; }
  drawOverlay(ts);
}

function drawOverlay(ts) {
  const W = ov.width, H = ov.height, dpr = W / box.w;
  octx.clearRect(0, 0, W, H);
  octx.lineWidth = 1 * dpr;
  if (state.grid) {
    octx.strokeStyle = 'rgba(255,255,255,0.35)'; octx.beginPath();
    for (const f of [1 / 3, 2 / 3]) { octx.moveTo(W * f, 0); octx.lineTo(W * f, H); octx.moveTo(0, H * f); octx.lineTo(W, H * f); }
    octx.stroke();
  }
  // 水平仪
  const lv = state.level && tilt != null; const levelOk = !lv || Math.abs(tilt) < 1.2;
  if (lv) {
    const L = Math.min(W, H) * 0.32, cx = W / 2, cy = H / 2, r = tilt * Math.PI / 180 * (state.flipLevel ? -1 : 1);
    octx.lineWidth = 2 * dpr; octx.strokeStyle = levelOk ? COL.ok : 'rgba(255,255,255,0.9)';
    octx.beginPath(); octx.moveTo(cx - L, cy); octx.lineTo(cx - L * 0.35, cy); octx.moveTo(cx + L * 0.35, cy); octx.lineTo(cx + L, cy); octx.stroke();
    if (!levelOk) {
      octx.strokeStyle = COL.accent; octx.beginPath();
      octx.moveTo(cx - Math.cos(r) * L * 0.3, cy - Math.sin(r) * L * 0.3); octx.lineTo(cx + Math.cos(r) * L * 0.3, cy + Math.sin(r) * L * 0.3); octx.stroke();
    }
  }
  let hint = '', ok = false, score = null;
  if (state.mode === 'off') hint = lv ? (levelOk ? t('level') : t('tilted', Math.abs(tilt).toFixed(1))) : '';
  else if (!subject) hint = t('searching');
  else {
    const b = subject.box;
    const dx = subject.cx - target.x, dy = subject.cy - target.y, dist = Math.hypot(dx, dy);
    const posOk = dist < 0.045; ok = posOk && levelOk;
    const col = ok ? COL.ok : COL.accent;
    // 主体框（四角）
    octx.strokeStyle = col; octx.lineWidth = 2.5 * dpr;
    const x = b.x * W, y = b.y * H, w = b.w * W, h = b.h * H, c = Math.min(w, h) * 0.22;
    octx.beginPath();
    for (const [px, py, sx, sy] of [[x, y, 1, 1], [x + w, y, -1, 1], [x, y + h, 1, -1], [x + w, y + h, -1, -1]]) { octx.moveTo(px + sx * c, py); octx.lineTo(px, py); octx.lineTo(px, py + sy * c); }
    octx.stroke();
    // 目标点与引导线
    const tx = target.x * W, ty = target.y * H, sx = subject.cx * W, sy = subject.cy * H;
    octx.beginPath(); octx.arc(tx, ty, 14 * dpr, 0, Math.PI * 2); octx.stroke();
    octx.fillStyle = col; octx.beginPath(); octx.arc(sx, sy, 4 * dpr, 0, Math.PI * 2); octx.fill();
    if (!posOk) {
      octx.setLineDash([6 * dpr, 6 * dpr]); octx.lineWidth = 1.5 * dpr;
      octx.beginPath(); octx.moveTo(sx, sy); octx.lineTo(tx, ty); octx.stroke(); octx.setLineDash([]);
    }
    score = Math.max(0, Math.round(100 - dist * 220 - (lv ? Math.abs(tilt) * 4 : 0)));
    if (ok) hint = t('aligned');
    else if (!posOk) {
      // 主体偏右 → 镜头往右移，主体就会在画面里往左走
      const parts = [];
      if (Math.abs(dx) > 0.03) parts.push(t(dx > 0 ? 'right' : 'left'));
      if (Math.abs(dy) > 0.03) parts.push(t(dy > 0 ? 'down' : 'up'));
      hint = t('move', parts);
      const area = subject.w * subject.h;
      if (subject.kind !== 'face' && area < 0.02) hint += t('closer');
    } else hint = t('straighten', Math.abs(tilt).toFixed(1));
    $('score').textContent = `${labelName(subject.label)} · ${t(target.rule)} · ${score}${t('pts')}`;
  }
  if (state.mode === 'off' || !subject) $('score').textContent = '';
  const h = $('hint'); h.textContent = hint; h.hidden = !hint; h.classList.toggle('ok', ok);
  if (ok !== aligned) { aligned = ok; alignedSince = ts; if (ok && navigator.vibrate) navigator.vibrate(15); }
  $('shutter').classList.toggle('ready', ok);
  // 自动拍
  const arc = $('ringArc');
  if (state.autoShoot && ok && ts - lastShot > 3000) {
    const p = Math.min(1, (ts - alignedSince) / 800);
    arc.style.strokeDashoffset = String(295.3 * (1 - p));
    if (p >= 1) { lastShot = ts; capture(); }
  } else arc.style.strokeDashoffset = '295.3';
}

// ---------- 拍照与 AI 裁剪 ----------
let captureGL = null, lastShots = null, reviewIdx = 1;
function capture() {
  const vw = video.videoWidth, vh = video.videoHeight; if (!vw) return;
  const fl = $('flash'); fl.style.transition = 'none'; fl.style.opacity = '0.7';
  requestAnimationFrame(() => { fl.style.transition = 'opacity .25s'; fl.style.opacity = '0'; });
  const cv = document.createElement('canvas'); cv.width = vw; cv.height = vh;
  if (!captureGL || captureGL.canvas.width !== vw || captureGL.canvas.height !== vh) captureGL = makeGL(cv, true);
  captureGL.draw(video, vw, vh, state.facing === 'user');
  const full = captureGL.canvas;
  const shotSub = subject ? { ...subject } : null, shotTarget = target ? { ...target } : null;
  const shotTilt = state.level && tilt != null ? tilt * (state.flipLevel ? -1 : 1) : 0;
  const orig = document.createElement('canvas'); orig.width = vw; orig.height = vh; orig.getContext('2d').drawImage(full, 0, 0);
  let ai = null, note = '';
  if (state.crop) ({ canvas: ai, note } = aiCrop(orig, shotSub, shotTarget, shotTilt));
  Promise.all([toBlob(orig), ai ? toBlob(ai) : null]).then(([o, a]) => {
    lastShots = { orig: o, ai: a, note };
    $('thumb').style.backgroundImage = `url(${URL.createObjectURL(a || o)})`;
    if (!state.autoShoot) openReview();
  });
}
const toBlob = (c) => new Promise((r) => c.toBlob(r, 'image/jpeg', 0.92));

function aiCrop(src, sub, tgt, tiltDeg) {
  const W = src.width, H = src.height;
  const rot = Math.abs(tiltDeg) > 0.4 && Math.abs(tiltDeg) < 12 ? -tiltDeg * Math.PI / 180 : 0;
  const c = Math.abs(Math.cos(rot)), s = Math.abs(Math.sin(rot));
  const k0 = Math.min(W / (W * c + H * s), H / (W * s + H * c)); // 扶正后不留黑边的最大比例
  let k = k0, ox = 0, oy = 0; const notes = [];
  if (rot) notes.push(t('cropTilt', Math.abs(tiltDeg).toFixed(1)));
  if (sub && tgt) {
    // 主体位置换算到扶正后的坐标（以画面中心为原点）
    const px = (sub.cx - 0.5) * W, py = (sub.cy - 0.5) * H;
    const rx = px * Math.cos(rot) - py * Math.sin(rot), ry = px * Math.sin(rot) + py * Math.cos(rot);
    k = Math.min(k0, 0.82);
    const cw = W * k, ch = H * k;
    // 裁剪框中心 ox,oy：让主体落在目标点
    ox = rx - (tgt.x - 0.5) * cw; oy = ry - (tgt.y - 0.5) * ch;
    // 限制裁剪框在可用区域内（近似：扶正后的内接框）
    const mx = (W * k0 - cw) / 2, my = (H * k0 - ch) / 2;
    ox = Math.max(-mx, Math.min(mx, ox)); oy = Math.max(-my, Math.min(my, oy));
    notes.push(t('cropPlace', t(tgt.rule)));
  }
  if (!rot && !(sub && tgt)) return { canvas: null, note: t('cropNone') };
  const cw = Math.round(W * k), ch = Math.round(H * k);
  const out = document.createElement('canvas'); out.width = cw; out.height = ch;
  const x = out.getContext('2d'); x.imageSmoothingQuality = 'high';
  x.translate(cw / 2 - ox, ch / 2 - oy); x.rotate(rot); x.drawImage(src, -W / 2, -H / 2);
  return { canvas: out, note: notes.join(lang === 'en' ? ', ' : '，') };
}

function openReview() {
  if (!lastShots) return;
  reviewIdx = lastShots.ai ? 1 : 0; $('tabAi').disabled = !lastShots.ai;
  showReview(); $('review').hidden = false;
}
let reviewUrl = null;
function showReview() {
  const b = reviewIdx === 1 ? lastShots.ai : lastShots.orig;
  if (reviewUrl) URL.revokeObjectURL(reviewUrl); reviewUrl = URL.createObjectURL(b);
  $('reviewImg').src = reviewUrl;
  $('tabAi').setAttribute('aria-pressed', String(reviewIdx === 1)); $('tabOrig').setAttribute('aria-pressed', String(reviewIdx === 0));
  $('revNote').textContent = (reviewIdx === 1 ? (lastShots.note || t('aiVersion')) : t('original')) + ' · ' + t('longPress');
  $('revSaveBoth').hidden = !lastShots.ai;
}
async function save(blobs) {
  const stamp = new Date().toISOString().slice(0, 19).replace(/[-:T]/g, '');
  const files = blobs.map((b, i) => new File([b], `evo_${stamp}_${i}.jpg`, { type: 'image/jpeg' }));
  try {
    if (navigator.canShare && navigator.canShare({ files })) { await navigator.share({ files }); return; }
  } catch (e) { if (e.name === 'AbortError') return; }
  $('revNote').textContent = t('cantSave');
}

// ---------- 界面 ----------
function buildUI() {
  const fwrap = $('filters');
  PRESETS.forEach((pr, i) => {
    const b = document.createElement('button'); b.setAttribute('aria-pressed', String(i === 0));
    const p = { ...Object.fromEntries(PARAMS.map((x) => [x.key, x.def])), ...pr.p };
    const sw = document.createElement('span'); sw.className = 'sw';
    const warm = p.temp * 40, l = 46 + p.exposure * 10 + p.fade * 12, sat = 20 + p.saturation * 35;
    sw.style.background = `linear-gradient(135deg, hsl(${30 + warm} ${sat}% ${l + 14}%), hsl(${200 - warm * 2 + p.tint * 40} ${sat}% ${l - 8}%))`;
    if (p.saturation === 0) sw.style.background = 'linear-gradient(135deg,#ddd,#333)';
    const nm = document.createElement('span'); nm.textContent = t('p' + i);
    b.append(sw, nm);
    b.onclick = () => { state.preset = i; state.params = p; [...fwrap.children].forEach((c, j) => c.setAttribute('aria-pressed', String(j === i))); syncSliders(); };
    fwrap.append(b);
  });
  const sl = $('sliders');
  for (const p of PARAMS) {
    const row = document.createElement('div'); row.className = 'row';
    row.innerHTML = `<label for="s_${p.key}">${t(p.key)}</label><input type="range" id="s_${p.key}" min="${p.min}" max="${p.max}" step="${p.step}"><output id="o_${p.key}"></output>`;
    sl.append(row);
    row.querySelector('input').oninput = (e) => { state.params[p.key] = +e.target.value; $('o_' + p.key).textContent = (+e.target.value).toFixed(2); };
  }
  syncSliders();
  document.querySelectorAll('.modes button').forEach((b) => b.onclick = () => {
    state.mode = b.dataset.mode; document.querySelectorAll('.modes button').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
  });
  $('shutter').onclick = capture;
  $('thumb').onclick = openReview;
  $('btnAuto').onclick = () => { state.autoShoot = !state.autoShoot; $('btnAuto').setAttribute('aria-pressed', String(state.autoShoot)); $('autolab').textContent = state.autoShoot ? t('autoOn') : ''; };
  $('btnAdjust').onclick = () => { $('adjust').hidden = false; };
  $('adjDone').onclick = () => { $('adjust').hidden = true; };
  $('btnFlip').onclick = async () => { state.facing = state.facing === 'user' ? 'environment' : 'user'; subject = null; aiRaw = null; try { await openCamera(); } catch (e) { $('hint').textContent = t('flipFail') + e.message; } };
  for (const [id, key] of [['optGrid', 'grid'], ['optLevel', 'level'], ['optCrop', 'crop'], ['optFlipLevel', 'flipLevel']]) $(id).onchange = (e) => { state[key] = e.target.checked; };
  $('revClose').onclick = () => { $('review').hidden = true; };
  $('tabAi').onclick = () => { reviewIdx = 1; showReview(); };
  $('tabOrig').onclick = () => { reviewIdx = 0; showReview(); };
  $('revSave').onclick = () => save([reviewIdx === 1 ? lastShots.ai : lastShots.orig]);
  $('revSaveBoth').onclick = () => save([lastShots.orig, lastShots.ai]);
}
function syncSliders() {
  for (const p of PARAMS) { const v = state.params[p.key]; $('s_' + p.key).value = v; $('o_' + p.key).textContent = v.toFixed(2); }
}

buildUI();
applyLang();
document.querySelectorAll('[data-seg]').forEach((seg) => seg.querySelectorAll('button').forEach((b) => b.onclick = () => setPref(seg.dataset.seg, b.dataset.v)));
matchMedia('(prefers-color-scheme: dark)').addEventListener?.('change', syncSegs);
$('btnStart').onclick = async () => {
  const err = $('startErr'); err.hidden = true;
  enableMotion(); // 必须在点击里请求，iOS 才会弹权限
  try {
    if (!navigator.mediaDevices?.getUserMedia) throw new Error(t('needHttps'));
    await openCamera();
    view = makeGL(viewCv, false);
    $('start').hidden = true;
    requestAnimationFrame(frame);
    loadModels();
  } catch (e) {
    err.textContent = (e.name === 'NotAllowedError' ? t('noPerm') : t('openFail') + e.message);
    err.hidden = false;
  }
};
