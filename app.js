// evo相机 网页版 v0.1
// 取景：getUserMedia -> WebGL 滤镜 -> 画布
// AI 构图：MediaPipe 人脸 / 物体检测（失败时用简易显著性检测），水平仪用加速度计
const $ = (id) => document.getElementById(id);

// ---------- 中英文 ----------
const I18N = {
  zh: {
    brand: '相机', intro: '实时识别画面主体，告诉你镜头往哪边移，构图到位就变绿。拍完还会自动扶正、裁剪出一张 AI 构图版。',
    open: '打开相机', modesLabel: 'AI 构图模式', modeAuto: 'AI 构图开', modeThirds: '三分法', modeCenter: '居中', modeOff: '关', tlMode: '构图', tlEv: '曝光', tlWb: '色温', tlRatio: '画幅', tlTimer: '定时', tlImport: '导入',
    flip: '切换前后摄像头', filtersLabel: '滤镜', lastPhoto: '查看上一张', shoot: '拍照', autoShoot: '构图到位自动拍', adjust: '参数调节', done: '完成',
    sectCompose: '构图', optGrid: '三分线网格', optLevel: '水平仪', optSound: '快门声', optStab: '录像防抖', optStabSub: '录像时自动抵消手抖，画面会略微放大', optHisto: '直方图', optHistoSub: '取景右上角显示亮度分布，方便判断过曝欠曝', evTip: '上下滑动调曝光', optAutoFrame: 'AI 自动取景', optAutoFrameSub: '识别到主体后自动放大，并移到最佳构图位置', optCrop: '拍后 AI 裁剪', optCropSub: '按构图规则自动扶正、裁剪出第二张',
    optFlip: '水平方向反转', optFlipSub: '如果扶正后反而更歪，打开这个', sectApp: '外观', theme: '主题', light: '浅色', dark: '深色', language: '语言',
    back: '返回拍摄', original: '原图', aiVersion: 'AI 构图', saveThis: '保存这张', saveBoth: '两张都保存', edEdit: '编辑', edAdj: '调整', edCrop: '裁剪', edCancel: '取消', edReset: '重置', edDone: '完成', edRotate: '旋转 90°', edOrig: '原始', edHold: '按住图片看修改前', edSaving: '正在生成…',
    exposure: '曝光', contrast: '对比', saturation: '饱和', temp: '色温', tint: '色调', fade: '褪色', grain: '颗粒', vignette: '暗角',
    p0: '原片',
    highlights: '高光', shadows: '阴影', sharpness: '锐度', leak: '漏光', halation: '光晕', aberration: '色散', film: '胶片曲线', strength: '滤镜强度', sectFilm: '胶片效果', optDate: '日期水印', optBorder: '相纸白边',
    starting: '正在启动…', engLoading: '识别：加载中', engine: '识别：', engFace: 'AI 人脸', engFaceLoading: 'AI 人脸（物体模型加载中）', engBoth: 'AI 人脸+物体', engSal: '简易显著性',
    flash: '闪光灯', timer: '定时', ratio: '画幅比例', zoom: '变焦', full: '全幅', noTorch: '这个浏览器不支持网页控制闪光灯', flash_off: '闪光灯：关', flash_on: '闪光灯：拍照时亮', flash_torch: '闪光灯：常亮', timerOn: (n) => `定时 ${n} 秒`, timerOff: '定时：关',
    import: '从相册导入', photo: '拍照', video: '录像', importing: '正在处理照片…', importFail: '这张照片打不开', noRecord: '这个浏览器不支持录像', videoNote: '带滤镜的视频',
    scanning: 'AI 正在构图…', alignMove: (p) => '手机' + p.join('、') + '移，对齐取景框', closer2: '再靠近一点', backoff: '后退一点', fit: '放大对齐', altBtn: '换一个构图',
    vCenter: '居中', vClose: '特写', vHalf: '半身', vFull: '全身', vLoose: '宽松', vThirdL: '左三分', vThirdR: '右三分', vSpaceL: '左侧留白', vSpaceR: '右侧留白', vLeftTop: '左上三分点', vRightTop: '右上三分点', vLeftBottom: '左下三分点', vRightBottom: '右下三分点',
    optHQ: '高清拍照', optHQSub: '拍照时切到最高分辨率（约 1200 万像素），按下快门后要等一下',
    searching: '寻找主体中…', noSubject: '没识别到主体，点一下画面来指定', locked: '已锁定', level: '水平 ✓', tilted: (d) => `倾斜 ${d}°`, aligned: '构图到位 ✓', straighten: (d) => `扶正手机（${d}°）`,
    move: (parts) => '镜头' + parts.join('、') + '移一点', right: '向右', left: '向左', down: '向下', up: '向上', closer: '，再靠近些',
    ruleCenter: '居中', ruleBig: '主体很大，居中', ruleFace: '人像居中略偏上', rulePerson: '远景人物放三分线', rulePersonBig: '人物居中', ruleGroup: '多人合影整体居中', ruleAnimal: '动物放三分线', ruleVehicle: '交通工具放三分线', ruleFood: '静物居中', ruleTall: '竖长主体居中', ruleThirds: '三分点', pts: '分',
    face: '人脸', subject: '主体', group: '合影', autoOn: '到位自动拍', longPress: '长按图片也可以存到相册',
    cropTilt: (d) => `扶正 ${d}°`, cropPlace: (r) => `主体放到${r}`, cropNone: '没有识别到主体，也不需要扶正',
    cantSave: '这个浏览器不能直接保存，请长按图片选择“存储到照片”', flipFail: '切换失败：',
    needHttps: '需要用 Safari 打开 https 网址才能使用相机', noPerm: '没有相机权限。请在 设置 > Safari > 相机 里允许，然后刷新。', openFail: '打开相机失败：',
    labels: { person: '人', cat: '猫', dog: '狗', bird: '鸟', car: '车', bicycle: '自行车', cup: '杯子', bottle: '瓶子', 'potted plant': '植物', chair: '椅子', laptop: '电脑', 'cell phone': '手机', book: '书', clock: '钟', vase: '花瓶', bench: '长椅', boat: '船', horse: '马', 'teddy bear': '玩偶', bowl: '碗', cake: '蛋糕', pizza: '披萨' },
  },
  en: {
    brand: ' Camera', intro: 'Finds the subject in real time, tells you which way to move, and turns green when the framing is right. After each shot it also saves a straightened, AI-cropped version.',
    open: 'Open camera', modesLabel: 'AI framing mode', modeAuto: 'AI framing on', modeThirds: 'Thirds', modeCenter: 'Center', modeOff: 'Off', tlMode: 'Framing', tlEv: 'EV', tlWb: 'WB', tlRatio: 'Ratio', tlTimer: 'Timer', tlImport: 'Import',
    flip: 'Switch camera', filtersLabel: 'Filters', lastPhoto: 'Last photo', shoot: 'Take photo', autoShoot: 'Shoot when framed', adjust: 'Adjust', done: 'Done',
    sectCompose: 'FRAMING', optGrid: 'Thirds grid', optLevel: 'Level', optSound: 'Shutter sound', optStab: 'Video stabilization', optStabSub: 'Smooths out hand shake while filming (slightly crops the frame)', optHisto: 'Histogram', optHistoSub: 'Shows brightness levels in the corner to spot over- or underexposure', evTip: 'Swipe up or down to adjust exposure', optAutoFrame: 'AI auto framing', optAutoFrameSub: 'Zooms in and moves to the best composition once a subject is found', optCrop: 'AI crop after shot', optCropSub: 'Saves a second, straightened and reframed copy',
    optFlip: 'Reverse level direction', optFlipSub: 'Turn on if straightening makes it worse', sectApp: 'APPEARANCE', theme: 'Theme', light: 'Light', dark: 'Dark', language: 'Language',
    back: 'Back', original: 'Original', aiVersion: 'AI framed', saveThis: 'Save this one', saveBoth: 'Save both', edEdit: 'Edit', edAdj: 'Adjust', edCrop: 'Crop', edCancel: 'Cancel', edReset: 'Reset', edDone: 'Done', edRotate: 'Rotate 90°', edOrig: 'Original', edHold: 'Press and hold the photo to see the before', edSaving: 'Saving…',
    exposure: 'Exposure', contrast: 'Contrast', saturation: 'Saturation', temp: 'Warmth', tint: 'Tint', fade: 'Fade', grain: 'Grain', vignette: 'Vignette',
    p0: 'Natural',
    highlights: 'Highlights', shadows: 'Shadows', sharpness: 'Sharpness', leak: 'Light leak', halation: 'Halation', aberration: 'Fringing', film: 'Film curve', strength: 'Filter strength', sectFilm: 'FILM EXTRAS', optDate: 'Date stamp', optBorder: 'White border',
    starting: 'Starting…', engLoading: 'Detection: loading', engine: 'Detection: ', engFace: 'AI faces', engFaceLoading: 'AI faces (objects loading)', engBoth: 'AI faces + objects', engSal: 'basic saliency',
    flash: 'Flash', timer: 'Timer', ratio: 'Aspect ratio', zoom: 'Zoom', full: 'Full', noTorch: 'This browser can’t control the flash', flash_off: 'Flash off', flash_on: 'Flash on capture', flash_torch: 'Torch on', timerOn: (n) => `Timer ${n}s`, timerOff: 'Timer off',
    import: 'Import from Photos', photo: 'Photo', video: 'Video', importing: 'Processing photo…', importFail: 'Couldn’t open this photo', noRecord: 'This browser can’t record video', videoNote: 'Video with filter',
    scanning: 'AI is framing…', alignMove: (p) => 'Move ' + p.join(' and ') + ' to fit the frame', closer2: 'Move a bit closer', backoff: 'Step back a little', fit: 'Zoom to fit', altBtn: 'Try another framing',
    vCenter: 'centered', vClose: 'close-up', vHalf: 'half body', vFull: 'full body', vLoose: 'loose', vThirdL: 'left third', vThirdR: 'right third', vSpaceL: 'space on right', vSpaceR: 'space on left', vLeftTop: 'upper-left third', vRightTop: 'upper-right third', vLeftBottom: 'lower-left third', vRightBottom: 'lower-right third',
    optHQ: 'High-res photos', optHQSub: 'Switches to full resolution (about 12 MP) when you shoot; takes a moment',
    searching: 'Looking for a subject…', noSubject: 'No subject found. Tap the screen to pick one', locked: 'locked', level: 'Level ✓', tilted: (d) => `Tilted ${d}°`, aligned: 'Framed ✓', straighten: (d) => `Straighten (${d}°)`,
    move: (parts) => 'Move ' + parts.join(' and ') + ' a bit', right: 'right', left: 'left', down: 'down', up: 'up', closer: ', get closer',
    ruleCenter: 'center', ruleBig: 'large subject, center', ruleFace: 'portrait, centered a bit high', rulePerson: 'distant person on a third', rulePersonBig: 'person centered', ruleGroup: 'group centered', ruleAnimal: 'animal on a third', ruleVehicle: 'vehicle on a third', ruleFood: 'still life centered', ruleTall: 'tall subject centered', ruleThirds: 'thirds point', pts: ' pts',
    face: 'face', subject: 'subject', autoOn: 'Auto shoot on', longPress: 'You can also long-press the image to save it',
    cropTilt: (d) => `straightened ${d}°`, cropPlace: (r) => `subject moved to ${r}`, cropNone: 'No subject found and already level',
    cantSave: 'This browser can’t save directly. Long-press the image and choose “Save to Photos”.', flipFail: 'Couldn’t switch: ',
    needHttps: 'Open the https link in Safari to use the camera', noPerm: 'No camera permission. Allow it in Settings > Safari > Camera, then reload.', openFail: 'Couldn’t open the camera: ',
    labels: {},
  },
};
// AI 构图 v3 的文字
Object.assign(I18N.zh, {
  sc_portrait: '人像', sc_group: '合影', sc_pet: '宠物', sc_food: '美食静物', sc_vehicle: '交通工具', sc_street: '街道', sc_people: '人物', sc_architecture: '建筑', sc_landscape: '风景', sc_plants: '植物', sc_night: '夜景', sc_general: '日常',
  elPeople: '人', elSky: '天空', elPlant: '植物', elBuilding: '建筑', elStreet: '街道', elAnimal: '动物', elFood: '食物', elNight: '暗光',
  pt_place: '主体位置', pt_size: '主体大小', pt_edge: '完整度', pt_horizon: '地平线', pt_level: '水平', pt_balance: '平衡感', pt_symmetry: '对称', pt_focus: '视觉焦点', tip_symmetry: '找中轴线，让画面左右对称', tip_focus: '画面太杂，靠近或点一下画面指定主体',
  tip_place: '按箭头移动手机，把主体放到框里的位置', tip_size: '调整距离，让主体大小合适', tip_edge: '主体被画面边缘切到了，留出一点空间', tip_horizon: '把地平线放到上或下三分线上', tip_level: '扶正手机，保持水平', tip_balance: '画面一侧太重，往另一边带一点',
  grade: (s) => (s >= 85 ? '很棒' : s >= 70 ? '不错' : s >= 55 ? '一般' : '待调整'),
  analyzing: 'AI 正在分析画面，请稳住手机', aimRing: '拍照角度引导 · 对准圆环', framing: 'AI 推荐构图，正在拉近…', aiDoneHint: 'AI 构图完成 ✓', closerBtn: '继续拉近', exitBtn: '退出构图', vAuto: 'AI 构图', recPrefix: '推荐', recApplied: '已应用推荐参数', goodShot: '画面不错，可以拍 ✓', vHzLow: '地平线放下三分', vHzHigh: '地平线放上三分',
  scoreTitle: '构图评分', scoreNote: '按摄影构图规则实时打分（位置、大小、完整、水平、平衡），点这里收起', sceneBtn: '场景和评分', recBtn: '应用推荐参数',
});
Object.assign(I18N.en, {
  sc_portrait: 'Portrait', sc_group: 'Group', sc_pet: 'Pet', sc_food: 'Food & still life', sc_vehicle: 'Vehicle', sc_street: 'Street', sc_people: 'People', sc_architecture: 'Architecture', sc_landscape: 'Landscape', sc_plants: 'Plants', sc_night: 'Night', sc_general: 'Everyday',
  elPeople: 'people', elSky: 'sky', elPlant: 'plants', elBuilding: 'buildings', elStreet: 'street', elAnimal: 'animal', elFood: 'food', elNight: 'low light',
  pt_place: 'Placement', pt_size: 'Subject size', pt_edge: 'Not cut off', pt_horizon: 'Horizon', pt_level: 'Level', pt_balance: 'Balance', pt_symmetry: 'Symmetry', pt_focus: 'Clear focus', tip_symmetry: 'Find the center line and keep it symmetric', tip_focus: 'Too busy. Move closer or tap to pick a subject',
  tip_place: 'Follow the arrow to put the subject where the frame shows', tip_size: 'Change your distance so the subject is the right size', tip_edge: 'The subject is cut off by the edge. Leave some room', tip_horizon: 'Put the horizon on the upper or lower third', tip_level: 'Hold the phone level', tip_balance: 'One side feels heavy. Shift the other way a bit',
  grade: (s) => (s >= 85 ? 'great' : s >= 70 ? 'good' : s >= 55 ? 'fair' : 'needs work'),
  analyzing: 'AI is reading the scene. Hold still', aimRing: 'Angle guide · aim at the ring', framing: 'AI framing, zooming in…', aiDoneHint: 'AI framing done ✓', closerBtn: 'Closer', exitBtn: 'Exit framing', vAuto: 'AI framing', recPrefix: 'Try', recApplied: 'Suggested settings applied', goodShot: 'Looks good, take it ✓', vHzLow: 'horizon low', vHzHigh: 'horizon high',
  scoreTitle: 'Composition score', scoreNote: 'Live score from composition rules (placement, size, cut-offs, level, balance). Tap to close', sceneBtn: 'Scene and score', recBtn: 'Apply suggested settings',
});
let lang = (() => { try { const v = localStorage.getItem('evo.lang'); if (v) return v; } catch (e) {} return 'en'; })(); // 默认英文
const t = (k, ...a) => { const v = I18N[lang][k] ?? I18N.zh[k]; return typeof v === 'function' ? v(...a) : v; };
let engineKey = 'engLoading';
function applyLang() {
  document.documentElement.lang = lang === 'en' ? 'en' : 'zh-CN';
  document.querySelectorAll('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
  requestAnimationFrame(() => { try { centerCap(); } catch (e) {} }); // 文字宽度变了，转盘重新居中
  document.querySelectorAll('[data-i18n-label]').forEach((el) => el.setAttribute('aria-label', t(el.dataset.i18nLabel)));
  document.querySelectorAll('#filters button, #editFilters button').forEach((b) => { const i = [...b.parentNode.children].indexOf(b); b.lastChild.textContent = t('p' + i); });
  document.querySelectorAll('#sliders label').forEach((l, i) => { l.textContent = t(PARAMS[i].key); });
  $('autolab').textContent = state.autoShoot ? t('autoOn') : '';
  showEngine();
  document.title = 'Evo Camera';
  syncSegs();
  if (typeof syncTopBar === 'function') syncTopBar();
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
  { key: 'highlights', min: -1, max: 1, step: 0.01, def: 0 },
  { key: 'shadows', min: -1, max: 1, step: 0.01, def: 0 },
  { key: 'sharpness', min: 0, max: 1, step: 0.01, def: 0 },
  { key: 'leak', min: 0, max: 1, step: 0.01, def: 0 },
  { key: 'halation', min: 0, max: 1, step: 0.01, def: 0 },
  { key: 'aberration', min: 0, max: 1, step: 0.01, def: 0 },
  { key: 'film', min: 0, max: 1, step: 0.01, def: 0 },
];
// 分离色调：[阴影 r,g,b, 高光 r,g,b, 强度]，只由滤镜预设决定
const NO_SPLIT = [0, 0, 0, 0, 0, 0, 0];
const PRESETS = [
  // 原片：偏自然真实，不加任何风格（只有所有画面共用的轻微校准）
  { p: {} }, // 原片：第一版，原样不加工
  // 2026-12-01 用户要求删掉其他滤镜，之后按要求一个一个加：新滤镜在这里加一行 { p: {...} }，并在 I18N 里加 p1、p2… 的中英文名

];
const state = {
  params: Object.fromEntries(PARAMS.map((p) => [p.key, p.def])),
  preset: 0,
  mode: 'off',
  autoShoot: false,
  facing: 'environment',
  grid: true, level: true, crop: true, flipLevel: false, autoFrame: true, ev: 0, wb: 0, sound: true, histo: false, stab: false,
  strength: 1, dateStamp: false, border: false, hq: true,
  cap: 'photo',
  ratio: '3:4', zoom: 1, dzoom: 1, lens: 'wide', flash: 'off', timer: 0,
};

const VS = `attribute vec2 p; varying vec2 uv; uniform float mirror;
void main(){ uv = vec2(mirror > 0.5 ? 1.0 - (p.x*0.5+0.5) : p.x*0.5+0.5, 0.5 - p.y*0.5); gl_Position = vec4(p,0.,1.); }`;
// uv 是输出画面坐标；crop 把它映射到源图里的裁剪区域（画幅比例 + 数码变焦）
const FS = `precision highp float; varying vec2 uv; uniform sampler2D tex;
uniform float exposure, contrast, saturation, temp, tint, fade, grain, vignette, highlights, shadows, sharpness, leak, halation, aberration, film, strength, seed, base;
uniform vec2 res, plook; uniform vec4 crop; uniform vec3 splitS, splitH, gain; uniform vec3 qi[9], qo[9]; uniform float qon; uniform mat3 lm; uniform vec3 lc[9]; uniform float lon; uniform sampler2D ltex; uniform float splitA;
float hash(vec2 q){ return fract(sin(dot(q, vec2(12.9898,78.233)) + seed) * 43758.5453); }
void main(){
  vec2 tuv = crop.xy + uv * crop.zw;
  vec3 o = texture2D(tex, tuv).rgb * gain;
  if (plook.x != 1.0 || plook.y != 1.0) { // 取景模仿成片的对比和饱和
    float pl = dot(o, vec3(0.299, 0.587, 0.114));
    o = mix(vec3(pl), o, plook.y); o = (o - 0.45) * plook.x + 0.45;
  }
  vec3 c = o;
  // 色散：越靠边红蓝通道错开越多，像老镜头
  if (aberration > 0.0) {
    vec2 dd = (uv - 0.5) * aberration * 0.012 * crop.zw;
    c.r = texture2D(tex, tuv + dd).r * gain.r; c.b = texture2D(tex, tuv - dd).b * gain.b;
  }
  if (sharpness > 0.0) {
    vec2 px = crop.zw / res;
    vec3 blur = (texture2D(tex, tuv + vec2(px.x, 0.0)).rgb + texture2D(tex, tuv - vec2(px.x, 0.0)).rgb + texture2D(tex, tuv + vec2(0.0, px.y)).rgb + texture2D(tex, tuv - vec2(0.0, px.y)).rgb) * 0.25;
    c += (c - blur) * sharpness * 1.6;
  }
  // 原片：回到第一版，相机画面原样输出，不做任何调色（base 保留给以后用）
  // 光晕：亮部向外渗出一圈偏红的光，胶片的标志
  if (halation > 0.0) {
    vec2 hr = crop.zw * vec2(res.y / res.x, 1.0) * 0.009;
    vec3 hs = vec3(0.0);
    for (int i = 0; i < 8; i++) {
      float a = float(i) * 0.785398;
      vec3 t = texture2D(tex, tuv + vec2(cos(a), sin(a)) * hr).rgb + texture2D(tex, tuv + vec2(cos(a + 0.39), sin(a + 0.39)) * hr * 2.2).rgb;
      hs += max(t - 1.4, 0.0);
    }
    float hl = dot(hs, vec3(0.333)) / 8.0;
    c += vec3(1.0, 0.32, 0.12) * hl * halation * 2.2;
  }
  // 滤镜色彩映射（从参考前后对比图拟合）：先 3×3 颜色矩阵，再每个通道一条明暗曲线
  if (lon > 0.5) {
    vec3 z = clamp(lm * c, 0.0, 1.0) * 8.0, y = lc[0];
    for (int i = 0; i < 8; i++) y += (lc[i+1] - lc[i]) * clamp(z - float(i), 0.0, 1.0);
    c = y;
  }
  c *= pow(2.0, exposure);
  c.r += temp * 0.08; c.b -= temp * 0.08; c.g += tint * 0.05;
  float l = dot(c, vec3(0.299, 0.587, 0.114));
  c += shadows * 0.35 * (1.0 - l) * (1.0 - l);
  c += highlights * 0.3 * l * l;
  c = (c - 0.5) * contrast + 0.5;
  l = dot(c, vec3(0.299, 0.587, 0.114));
  c = mix(vec3(l), c, saturation);
  if (splitA > 0.0) {
    float sl = clamp(l, 0.0, 1.0);
    c = mix(c, c * 0.6 + splitS * 0.4, splitA * (1.0 - sl) * 0.8);
    c = mix(c, c * 0.7 + splitH * 0.3, splitA * sl * 0.8);
  }
  // 胶片曲线：暗部抬起一点、高光柔和滚降，不会死白
  if (film > 0.0) {
    vec3 fc = clamp(c, 0.0, 1.5);
    vec3 toe = fc * fc * (3.0 - 2.0 * fc);
    vec3 sh = 1.0 - exp(-fc * 2.2);
    vec3 fl = mix(toe, sh / (1.0 - exp(-2.2)), smoothstep(0.35, 0.85, fc));
    c = mix(c, fl * 0.96 + 0.025, film);
  }
  c = c * (1.0 - fade * 0.22) + fade * 0.1;
  vec2 d = uv - 0.5; d.x *= res.x / res.y;
  float v = smoothstep(0.85, 0.25, length(d) / max(1.0, res.x / res.y) * 1.25);
  c *= mix(1.0, v, vignette);
  if (leak > 0.0) {
    float lk = smoothstep(0.75, 0.0, distance(uv, vec2(1.05, 0.15))) + 0.6 * smoothstep(0.5, 0.0, distance(uv, vec2(-0.05, 0.95)));
    c = 1.0 - (1.0 - c) * (1.0 - vec3(1.0, 0.45, 0.15) * lk * leak * 0.8);
  }
  // 颗粒：中间调最明显、亮部暗部少，两种大小叠加，带一点彩色
  if (grain > 0.0) {
    float gs = max(1.0, res.y / 1400.0);
    vec2 g = floor(uv * res / gs), g2 = floor(uv * res / (gs * 2.0));
    float n = (hash(g) - 0.5) * 0.65 + (hash(g2 + 17.0) - 0.5) * 0.35;
    float gl = clamp(dot(c, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
    float amt = grain * 0.2 * (0.35 + 2.6 * gl * (1.0 - gl));
    c += n * amt + (vec3(hash(g + 3.1), hash(g + 5.7), hash(g + 9.3)) - 0.5) * amt * 0.25;
  }
  c = mix(o, c, strength);
  c = clamp(c, 0.0, 1.0);
  if (qon > 0.5) { // 成片按取景的明暗分布逐段映射（每个颜色通道一条曲线）
    vec3 y = c;
    for (int i = 0; i < 8; i++) { vec3 t = clamp((c - qi[i]) / max(qi[i+1] - qi[i], vec3(1e-4)), 0.0, 1.0); y = mix(y, mix(qo[i], qo[i+1], t), step(qi[i], c) * (1.0 - step(qi[i+1], c))); }
    c = y;
  }
  gl_FragColor = vec4(c, 1.0);
}`;

// 拍照时临时切到高分辨率，系统的自动曝光/白平衡会和取景时略有不同：
// 拍照前后各取一小块画面算平均色，按比例校回来，保证拍出来和取景看到的一样
// 成片对齐取景：拍照前先把取景画面按同样设置渲染一张小图量出颜色/对比，
// 高清成片渲染后再量一次，用每个通道的"平均+反差"把成片映射回取景的样子（iPhone 高清帧自带的偏暖、加对比都被抵消）
const QS = [0.02, 0.1, 0.25, 0.5, 0.75, 0.9, 0.98];
let outMap = null, statGL = null;
const statCv2 = document.createElement('canvas'); statCv2.width = 96; statCv2.height = 72;
const statCtx = statCv2.getContext('2d', { willReadFrequently: true });
function statsOf(cv) { // 每个通道的明暗分位点
  try {
    statCtx.drawImage(cv, 0, 0, 96, 72);
    const d = statCtx.getImageData(0, 0, 96, 72).data, ch = [[], [], []];
    for (let i = 0; i < d.length; i += 4) for (let k = 0; k < 3; k++) ch[k].push(d[i + k] / 255);
    return ch.map((a) => { a.sort((x, y) => x - y); return QS.map((q) => a[Math.floor(q * (a.length - 1))]); });
  } catch (e) { return null; }
}
function makeOutMap(pre, post) { // 成片分位点 → 取景分位点，两端补 0 和 1，保证单调且改动不过大
  const qi = new Float32Array(27), qo = new Float32Array(27);
  for (let k = 0; k < 3; k++) {
    let li = 0, lo = 0;
    for (let n = 0; n < 9; n++) {
      let a = n === 0 ? 0 : n === 8 ? 1 : post[k][n - 1], b = n === 0 ? 0 : n === 8 ? 1 : pre[k][n - 1];
      if (n > 0) { a = Math.max(a, li + 0.004); b = Math.max(b, lo); }
      if (n > 0 && n < 8) b = clampN(b, a - 0.22, a + 0.22);
      if (n === 8) { a = Math.max(a, 1); b = 1; }
      qi[n * 3 + k] = a; qo[n * 3 + k] = b; li = a; lo = b;
    }
  }
  return { qi, qo };
}
let drawGain = null, drawLook = null; // 拍高清帧时让成片按取景器颜色出图（用户以取景器为准）
// 取景校色：iPhone 拍高清帧时系统处理出来的颜色（更暖、更浓）和取景画面不同，用户要以成片为准。
// 每拍一张，就用"高清帧平均色 / 取景平均色"更新这个比例并记住，取景按它校色，成片保持原样
const clampN = (v, a, b) => Math.max(a, Math.min(b, v));
// 学到的值都限制在小范围内，防止一次拍偏（手指挡镜头、换场景、曝光没稳）把取景带歪
const fixGain = (v) => v.map((g) => clampN(+g || 1, 0.9, 1.12));
const fixLook = (v) => [clampN(+v[0] || 1, 0.94, 1.12), clampN(+v[1] || 1, 0.95, 1.25)];
// previewGain 现在由自动白平衡实时计算：网页拿到的相机画面每次偏色不一样（有时偏绿、有时正常），固定校正会一会儿绿一会儿粉
let previewGain = [1, 1, 1];
const awbCv = document.createElement('canvas'); awbCv.width = 48; awbCv.height = 36;
const awbCtx = awbCv.getContext('2d', { willReadFrequently: true });
let lastAwb = 0;
function autoWB(ts) {
  if (ts - lastAwb < 400 || capturing || !video.videoWidth) return; lastAwb = ts;
  let d; try { const r = srcRect(); awbCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, 48, 36); d = awbCtx.getImageData(0, 0, 48, 36).data; } catch (e) { return; }
  // 找画面里接近白色/灰色的地方（不太暗、不过曝、颜色很淡），看它们偏哪个颜色
  let R = 0, G = 0, B = 0, n = 0;
  for (let i = 0; i < d.length; i += 4) {
    const r = d[i], g = d[i + 1], b = d[i + 2], mx = Math.max(r, g, b), mn = Math.min(r, g, b);
    if (mx < 40 || mx > 245 || (mx - mn) / mx > 0.2) continue;
    R += r; G += g; B += b; n++;
  }
  let t = [1, 1, 1];
  if (n > 40) {
    // 抵消大部分偏色（用户要颜色更正），只留一点环境光的味道
    const gr = Math.pow(G / R, 0.85), gb = Math.pow(G / B, 0.85); // 颜色更正：抵消 85% 的偏色
    t = [clampN(gr, 0.88, 1.15), 1, clampN(gb, 0.88, 1.15)];
    const L = 0.299 * t[0] + 0.587 + 0.114 * t[2]; t = t.map((v) => v / L);
  }
  const k = previewGain[0] === 1 && previewGain[2] === 1 ? 1 : 0.2; // 第一次直接到位，之后慢慢跟，避免画面颜色跳
  previewGain = previewGain.map((g, i) => g + (t[i] - g) * k);
  newVideoFrame = true;
}
// 除了颜色，高清帧的对比度和饱和度也和取景不同：一起学，取景按 [对比, 饱和] 校正
let previewLook = (() => { try { const v = JSON.parse(localStorage.getItem('evo.plook4')); if (Array.isArray(v) && v.length === 2) return fixLook(v); } catch (e) {} return [1.0, 1.0]; })();
const meanCv = document.createElement('canvas'); meanCv.width = 32; meanCv.height = 24;
const meanCtx = meanCv.getContext('2d', { willReadFrequently: true });
function frameMean() {
  try {
    const r = srcRect(); meanCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, 32, 24);
    const d = meanCtx.getImageData(0, 0, 32, 24).data, n = d.length / 4; const m = [0, 0, 0]; let l1 = 0, l2 = 0, sat = 0;
    for (let i = 0; i < d.length; i += 4) {
      const r = d[i], g = d[i + 1], b = d[i + 2], l = r * 0.299 + g * 0.587 + b * 0.114, mx = Math.max(r, g, b), mn = Math.min(r, g, b);
      m[0] += r; m[1] += g; m[2] += b; l1 += l; l2 += l * l; sat += mx ? (mx - mn) / mx : 0;
    }
    const lm = l1 / n, out = m.map((v) => v / n + 1);
    out.lstd = Math.sqrt(Math.max(1, l2 / n - lm * lm)); out.lm = lm + 1; out.sat = sat / n + 0.01;
    return out;
  } catch (e) { return null; }
}
function makeGL(canvas, preserve) {
  const gl = canvas.getContext('webgl', { preserveDrawingBuffer: !!preserve, premultipliedAlpha: false, antialias: false, alpha: false, depth: false, stencil: false, powerPreference: 'high-performance' });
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
  const u = {}; for (const n of [...PARAMS.map((p) => p.key), 'strength', 'seed', 'base', 'gain', 'plook', 'res', 'mirror', 'crop', 'splitS', 'splitH', 'splitA', 'qon', 'lon', 'lm', 'ltex']) u[n] = gl.getUniformLocation(prog, n);
  // 局部亮度小图：每次绘制前把源画面缩到 64×48，传到第 1 号纹理
  const lcv = document.createElement('canvas'); lcv.width = 64; lcv.height = 48; const lctx = lcv.getContext('2d');
  const ltexO = gl.createTexture(); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, ltexO);
  for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, 1, 1, 0, gl.RGB, gl.UNSIGNED_BYTE, new Uint8Array([128, 128, 128]));
  gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, tex);
  u.lc = gl.getUniformLocation(prog, 'lc'); u.qi = gl.getUniformLocation(prog, 'qi'); u.qo = gl.getUniformLocation(prog, 'qo');
  return {
    canvas, draw(src, w, h, mirror, crop, params, strength, base) {
      const P = params || state.params, S = P.split || NO_SPLIT;
      gl.viewport(0, 0, canvas.width, canvas.height);
      const c = crop || [0, 0, 1, 1]; gl.uniform4f(u.crop, c[0], c[1], c[2], c[3]);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, src);
      for (const p of PARAMS) gl.uniform1f(u[p.key], P[p.key] ?? p.def);
      if (!params) { gl.uniform1f(u.exposure, (P.exposure ?? 0) + state.ev); gl.uniform1f(u.temp, (P.temp ?? 0) + state.wb); } // 取景和拍照都带上滑动调的曝光
      gl.uniform1f(u.strength, strength ?? state.strength);
      const live = !drawGain && (!params || base); // 取景画面（拍高清时 drawGain 会设成 1，成片不校）
      const G = drawGain || (live ? previewGain : [1, 1, 1]); gl.uniform3f(u.gain, G[0], G[1], G[2]);
      const L = drawLook || (live ? previewLook : [1, 1]); gl.uniform2f(u.plook, L[0], L[1]);
      gl.uniform1f(u.base, (base ?? !params) ? 1 : 0); // 相机画面才做色彩校准，导入/编辑的照片不动
      gl.uniform3f(u.splitS, S[0], S[1], S[2]); gl.uniform3f(u.splitH, S[3], S[4], S[5]); gl.uniform1f(u.splitA, S[6]);
      const LT = P.lut; gl.uniform1f(u.lon, LT ? 1 : 0); if (LT) { gl.uniformMatrix3fv(u.lm, false, LT.mt || (LT.mt = new Float32Array([0, 1, 2].flatMap((c) => [0, 1, 2].map((r) => LT.M[r][c]))))); gl.uniform3fv(u.lc, LT.ct || (LT.ct = new Float32Array([...Array(9)].flatMap((_, k) => [0, 1, 2].map((ch) => LT.C[ch][k]))))); }
      if (base ?? !params) { try { lctx.drawImage(src, 0, 0, 64, 48); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, ltexO); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, lcv); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, tex); } catch (e) {} }
      gl.uniform1i(u.ltex, 1);
      gl.uniform1f(u.qon, outMap ? 1 : 0); if (outMap) { gl.uniform3fv(u.qi, outMap.qi); gl.uniform3fv(u.qo, outMap.qo); }
      gl.uniform1f(u.seed, capturing ? 3.7 : (performance.now() % 1000) / 100);
      gl.uniform2f(u.res, w, h); gl.uniform1f(u.mirror, mirror ? 1 : 0);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    },
  };
}

// ---------- 相机 ----------
const video = document.createElement('video');
video.setAttribute('playsinline', ''); video.muted = true; video.autoplay = true;
let stream = null, view = null;
let lenses = {}, teleX = 5, torchOK = false;
// 取景用 1280×960（4:3，和照片传感器比例一致，流畅优先）；拍照时临时切到 4032×3024 取一张高清帧
// 取景 1920×1440 原生 4:3 高清（用户要求不降分辨率）；流畅靠减轻 AI 计算、变焦时暂停识别来保证
// 60 帧取景：快速移动时画面更连贯，不会一顿一顿像撕裂（iPhone 支持 1920×1440@60，不支持时系统自动用 30）
const PREVIEW_RES = { width: { ideal: 1920 }, height: { ideal: 1440 }, aspectRatio: { ideal: 4 / 3 }, frameRate: { ideal: 60 } };
const PHOTO_RES = { width: { ideal: 4032 }, height: { ideal: 3024 } };
// hw：用系统的多镜头虚拟相机 + 硬件变焦时，切换镜头是平滑的，不用重开相机
let hw = null, camInfo = ''; // { min, max, ultra }，ultra 表示变焦 1.0 对应超广角
const MAX_ZOOM = 25; // 和 iPhone 原相机一样最多 25×
async function findLenses() {
  // iPhone 的后置镜头在网页里会以不同设备出现（广角 / 超广角 / 长焦）
  try {
    const devs = (await navigator.mediaDevices.enumerateDevices()).filter((d) => d.kind === 'videoinput');
    for (const d of devs) {
      const l = d.label.toLowerCase();
      if (/front|前/.test(l)) continue;
      if (/triple|三镜头|三摄/.test(l)) lenses.triple = d.deviceId;
      else if (/dual wide|双广角/.test(l)) lenses.dualWide = d.deviceId;
      else if (/ultra ?wide|超广角/.test(l)) lenses.ultra = d.deviceId;
      else if (/telephoto|长焦/.test(l)) lenses.tele = d.deviceId;
      else if (/^back camera$|后置相机$|^后置摄像头$|back camera/.test(l) && !/dual|triple|双|三/.test(l)) lenses.wide = lenses.wide || d.deviceId;
    }
  } catch (e) {}
}
async function openCamera() {
  if (stream) stream.getTracks().forEach((t) => t.stop());
  const multi = state.facing === 'environment' && !lenses.noHw ? (lenses.triple || lenses.dualWide) : null;
  const lensId = multi || (state.facing === 'environment' && state.lens !== 'wide' ? lenses[state.lens] : (state.facing === 'environment' ? lenses.wide : null));
  const v = { ...PREVIEW_RES };
  if (lensId) v.deviceId = { exact: lensId }; else v.facingMode = state.facing;
  try { stream = await navigator.mediaDevices.getUserMedia({ audio: false, video: v }); }
  catch (e) {
    if (!lensId) throw e;
    state.lens = 'wide'; stream = await navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: state.facing, ...PREVIEW_RES } });
  }
  const track = stream.getVideoTracks()[0];
  const caps = track.getCapabilities ? track.getCapabilities() : {};
  torchOK = !!caps.torch;
  hw = null;
  if (multi && caps.zoom && caps.zoom.max > caps.zoom.min) {
    // 硬件变焦值和显示倍数的换算：用相机打开时的默认变焦值当作 1×（iPhone 原相机默认就是 1×）。
    // 默认值是 2 说明 1.0 对应超广角；是 1 说明浏览器已经按 1× 换算好了（之前一律按 2 算，1× 变成了原相机的 2×）
    const def = track.getSettings ? track.getSettings().zoom : undefined;
    const scale = def >= 1.5 ? def : 1;
    hw = { min: caps.zoom.min, max: caps.zoom.max, scale, ultra: caps.zoom.min / scale <= 0.55 };
    camInfo = `zoom ${caps.zoom.min}–${caps.zoom.max}, default ${def}, ×${scale}`;
    hwApplied = def || caps.zoom.min; hwAppliedNext = null;
    state.lens = 'wide'; state.dzoom = 1;
    await applyHwZoom(state.zoom);
  } else if (multi) {
    // 浏览器不支持硬件变焦：退回到分别打开每个镜头的方式
    lenses.noHw = true; return openCamera();
  }
  video.srcObject = stream;
  await video.play();
  await new Promise((r) => (video.videoWidth ? r() : video.addEventListener('loadedmetadata', r, { once: true })));
  layout();
  if (state.flash === 'torch') setTorch(true);
  renderLenses();
}

// ---------- 画幅、变焦、闪光灯、定时 ----------
const RATIOS = { '3:4': 3 / 4, '1:1': 1, '9:16': 9 / 16, '4:3': 4 / 3, full: 0 };
// AI 自动取景：在硬件变焦之外再做一层数码裁剪（af.z 倍，中心偏移 af.px/af.py，单位是硬件画面的比例），
// 这样不用移动手机，画面就能直接放大并移到推荐构图的位置
let af = { z: 1, px: 0, py: 0 }, afGoal = null, afBase = null, reframeUntil = 0, ignoreUpTo = 0, manualZoomAt = 0;
function srcRect() {
  const vw = video.videoWidth || 3, vh = video.videoHeight || 4; let w = vw, h = vh;
  let r = RATIOS[state.ratio]; if (r && vw > vh) r = 1 / r; // 横拿手机时比例跟着转
  if (r) { if (w / h > r) w = h * r; else h = w / r; }
  const dz = hwDigital(); w /= dz; h /= dz;
  const bw = w, bh = h; w /= af.z; h /= af.z;
  const sx = Math.max(0, Math.min(vw - w, (vw - w) / 2 + af.px * bw)), sy = Math.max(0, Math.min(vh - h, (vh - h) / 2 + af.py * bh));
  return { sx, sy, sw: w, sh: h, vw, vh };
}
const afIdle = () => af.z < 1.01 && Math.abs(af.px) < 0.002 && Math.abs(af.py) < 0.002 && !afGoal;
function stepAf(ts) {
  if (!afGoal) return;
  const dt = Math.min(0.05, (ts - (stepAf.last || ts)) / 1000), a = 1 - Math.exp(-dt / 0.12); stepAf.last = ts;
  let done = true;
  for (const k of ['z', 'px', 'py']) { af[k] += (afGoal[k] - af[k]) * a; if (Math.abs(afGoal[k] - af[k]) > 0.002) done = false; }
  if (done) { af = { ...afGoal }; afGoal = null; renderLenses(); }
  newVideoFrame = true;
}
// 把旧画面坐标换算到新画面坐标（p' = 0.5 + (p - c) * k），识别结果、锁定、构图框一起换算，避免框乱跳
function remapAll(c, k) {
  const P = (o) => { if (!o) return; if (o.cx != null) { o.cx = 0.5 + (o.cx - c.x) * k; o.cy = 0.5 + (o.cy - c.y) * k; } if (o.w != null) { o.w *= k; o.h *= k; } if (o.box) o.box = { x: o.cx - o.w / 2, y: o.cy - o.h / 2, w: o.w, h: o.h }; };
  P(subject); if (plan) P(plan.at);
  if (lock) { if (lock.mode === 'track') lock = { mode: 'det', auto: lock.auto, label: lock.label, kind: lock.kind, cx: lock.cx, cy: lock.cy, w: lock.w, h: lock.h, lost: 0 }; P(lock); }
  if (fgoal) { fgoal.cx = 0.5 + (fgoal.cx - c.x) * k; fgoal.cy = 0.5 + (fgoal.cy - c.y) * k; fgoal.s *= k; }
  if (fsm) { fsm.cx = 0.5 + (fsm.cx - c.x) * k; fsm.cy = 0.5 + (fsm.cy - c.y) * k; fsm.s *= k; }
  aiFaces = []; aiObjs = []; salCache = null; salSeen = 0; pending = null; stableN = 0;
  reframeUntil = performance.now() + 650; ignoreUpTo = Infinity;
}
// 按推荐取景框自动放大并移过去：尽量用硬件变焦（更清晰），硬件放大后够不着的偏移再用数码裁剪补上
function autoFrame() {
  const f = fgoal || fsm; if (!f || !plan) return false;
  // 推荐框换算到"硬件画面"坐标
  const fbx = 0.5 + af.px + (f.cx - 0.5) / af.z, fby = 0.5 + af.py + (f.cy - 0.5) / af.z, sb = f.s / af.z;
  let Zt = Math.min(1 / sb, MAX_ZOOM / state.zoom);
  if (Zt < 1.05 && afIdle()) return false; // 已经够大，不用再放大
  const m = Math.max(Math.abs(fbx - 0.5), Math.abs(fby - 0.5));
  let zh = hw ? Math.min(Zt, 1 / (2 * m + 1 / Zt)) : 1; // 硬件放大后偏移变大，留出数码裁剪能平移的余量
  zh = Math.max(minZoom() / state.zoom, Math.min(hw ? hw.max / hw.scale / state.zoom : 1, zh));
  // 数码裁剪最多 3 倍保住清晰度；偏得太多时宁可多放大一点，也要把主体移到构图位置
  const dz0 = Zt / zh, dz = Math.max(1, Math.min(3, Math.max(dz0, Math.min(dz0 * 1.3, 1 / Math.max(0.34, 1 - 2 * m * zh)))));
  const lim = (1 - 1 / dz) / 2;
  const goal = { z: dz, px: Math.max(-lim, Math.min(lim, (fbx - 0.5) * zh)), py: Math.max(-lim, Math.min(lim, (fby - 0.5) * zh)) };
  // 旧画面 → 新画面：先回到硬件画面，再按新的硬件倍数和裁剪换算
  const k = zh * dz / af.z;
  const c = { x: 0.5 + (0.5 + goal.px / zh - 0.5 - af.px) * af.z, y: 0.5 + (0.5 + goal.py / zh - 0.5 - af.py) * af.z };
  remapAll(c, k);
  if (afBase == null) afBase = state.zoom;
  afGoal = goal;
  if (hw && Math.abs(zh - 1) > 0.01) liveZoom(state.zoom * zh, true);
  okLatched = false;
  if (navigator.vibrate) navigator.vibrate(8);
  return true;
}
// 主体没了 / 用户手动变焦 / 切模式：把自动取景收回来
function resetFrame(restoreZoom) {
  if (afBase == null && afIdle()) return;
  afGoal = { z: 1, px: 0, py: 0 };
  if (restoreZoom && hw && afBase != null && Math.abs(state.zoom - afBase) > 0.01) liveZoom(afBase, true);
  afBase = null;
  aiFaces = []; aiObjs = []; reframeUntil = performance.now() + 650; ignoreUpTo = Infinity;
}
const cropUV = (r) => [r.sx / r.vw, r.sy / r.vh, r.sw / r.vw, r.sh / r.vh];
// ---------- 录像防抖（软件电子防抖）----------
// 每帧把画面缩成 128×96 的灰度小图，和上一帧做块匹配算出整体抖动的位移；
// 把相机轨迹平滑后，取景/录像框在留出的 5% 边距里反向移动，抵消手抖（取景看到的就是录下来的）
const STAB_M = 1.1, SW_ = 128, SH_ = 96, SRCH = 12;
const stabCv = document.createElement('canvas'); const stabCtx = stabCv.getContext('2d', { willReadFrequently: true });
let stab = { prev: null, px: 0, py: 0, sx: 0, sy: 0, ox: 0, oy: 0 };
const stabOn = () => state.stab && state.cap === 'video';
function stabReset() { stab = { prev: null, px: 0, py: 0, sx: 0, sy: 0, ox: 0, oy: 0 }; }
function stabStep() {
  if (!stabOn() || !video.videoWidth) { if (stab.prev) stabReset(); return; }
  const land = video.videoWidth >= video.videoHeight, W = land ? SW_ : SH_, H = land ? SH_ : SW_;
  if (stabCv.width !== W || stabCv.height !== H) { stabCv.width = W; stabCv.height = H; stab.prev = null; }
  let d; try { stabCtx.drawImage(video, 0, 0, W, H); d = stabCtx.getImageData(0, 0, W, H).data; } catch (e) { return; }
  const cur = new Float32Array(W * H); let m = 0;
  for (let i = 0, j = 0; j < cur.length; i += 4, j++) { const l = d[i] * 0.3 + d[i + 1] * 0.59 + d[i + 2] * 0.11; cur[j] = l; m += l; }
  m /= cur.length; for (let j = 0; j < cur.length; j++) cur[j] -= m; // 去掉整体亮度变化（自动曝光）
  const prev = stab.prev; stab.prev = cur; if (!prev) return;
  // 块匹配：找让 cur(x+dx, y+dy) ≈ prev(x, y) 的位移
  const cost = new Float32Array((2 * SRCH + 1) ** 2); let best = Infinity, bx = 0, by = 0;
  for (let dy = -SRCH; dy <= SRCH; dy++) for (let dx = -SRCH; dx <= SRCH; dx++) {
    let e = 0;
    for (let y = SRCH; y < H - SRCH; y += 2) { const ro = y * W, rc = (y + dy) * W + dx; for (let x = SRCH + (y & 2 ? 1 : 0); x < W - SRCH; x += 2) e += Math.abs(cur[rc + x] - prev[ro + x]); }
    cost[(dy + SRCH) * (2 * SRCH + 1) + dx + SRCH] = e; if (e < best) { best = e; bx = dx; by = dy; }
  }
  const C = (x, y) => cost[(y + SRCH) * (2 * SRCH + 1) + x + SRCH];
  const sub = (a, b, c) => { const den = a - 2 * b + c; return den > 0 ? Math.max(-0.5, Math.min(0.5, (a - c) / (2 * den))) : 0; };
  let fx = bx, fy = by;
  if (Math.abs(bx) < SRCH) fx += sub(C(bx - 1, by), best, C(bx + 1, by));
  if (Math.abs(by) < SRCH) fy += sub(C(bx, by - 1), best, C(bx, by + 1));
  if (Math.abs(bx) >= SRCH || Math.abs(by) >= SRCH) { fx = 0; fy = 0; stab.sx = stab.px; stab.sy = stab.py; } // 动得太快（转身、甩镜头）就不追，直接跟上
  // 相机轨迹（画面坐标 0–1），平滑后的差值就是要抵消的抖动
  stab.px += fx / W; stab.py += fy / H;
  const k = 0.07; stab.sx += (stab.px - stab.sx) * k; stab.sy += (stab.py - stab.sy) * k;
  const lim = (1 - 1 / STAB_M) / 2 * 0.98;
  let ox = stab.px - stab.sx, oy = stab.py - stab.sy;
  if (Math.abs(ox) > lim) { ox = Math.sign(ox) * lim; stab.sx = stab.px - ox; }
  if (Math.abs(oy) > lim) { oy = Math.sign(oy) * lim; stab.sy = stab.py - oy; }
  stab.ox = ox; stab.oy = oy;
}
function viewUV(r) {
  const c = cropUV(r); if (!stabOn()) return c;
  const w = c[2] / STAB_M, h = c[3] / STAB_M;
  return [c[0] + (c[2] - w) / 2 + stab.ox * c[2], c[1] + (c[3] - h) / 2 + stab.oy * c[3], w, h];
}
function zoomStops() {
  if (state.facing === 'user') return [1, 2];
  const s = []; if (hw ? hw.ultra : lenses.ultra) s.push(0.5); s.push(1, 2); s.push(lenses.tele || (hw && hw.max / hw.scale >= 4) ? teleX : 3); return s;
}
// 倍数按钮：和 iPhone 原相机一样，当前那颗显示精确倍数（如 1.6×），其余显示 .5 / 2 / 5
const fmtZ = (z) => (Math.round(z * 10) / 10).toString().replace(/^0\./, '0.');
function renderLenses() {
  const el = $('lenses'), stops = zoomStops();
  if (el.dataset.stops !== stops.join(',')) {
    el.textContent = ''; el.dataset.stops = stops.join(',');
    for (const z of stops) { const b = document.createElement('button'); b.dataset.z = z; el.append(b); }
  }
  let active = stops[0];
  for (const z of stops) if (state.zoom >= z - 0.01) active = z;
  for (const b of el.children) {
    const z = +b.dataset.z, on = z === active;
    if (b.getAttribute('aria-pressed') !== String(on)) b.setAttribute('aria-pressed', String(on));
    const txt = on ? fmtZ(state.zoom * af.z) + '×' : (z < 1 ? '.5' : String(z));
    if (b.textContent !== txt) b.textContent = txt;
  }
  drawDial();
}
const minZoom = () => (hw ? Math.max(0.5, Math.min(1, hw.min / hw.scale)) : lenses.ultra && state.facing === 'environment' ? 0.5 : 1);
// 平滑过渡到目标倍数（按对数插值，看起来匀速）
let zoomAnim = 0;
function animateZoom(to) {
  to = Math.max(minZoom(), Math.min(MAX_ZOOM, to));
  if (!hw) return setZoom(to); // 不支持硬件变焦时换镜头要重开相机，没法做动画
  liveZoom(to);
}
// 拖动 / 双指时：手指只更新"想要的倍数"，由一个 rAF 循环平滑追过去，
// 硬件变焦最多每 90ms 下发一次（每次下发都会让相机管线停顿一下），转盘每帧只画一次
let zoomWant = null, zoomLoop = 0, lastHwSend = 0, lastZoomTs = 0;
function liveZoom(z, auto) {
  if (!auto) { manualZoomAt = performance.now(); if (plan) plan.framed = true; resetFrame(false); }
  zoomWant = Math.max(minZoom(), Math.min(MAX_ZOOM, z));
  if (!zoomLoop) { lastZoomTs = performance.now(); zoomLoop = requestAnimationFrame(zoomTick); }
}
function zoomTick(ts) {
  zoomLoop = 0; if (zoomWant == null) return;
  const dt = Math.min(0.05, (ts - lastZoomTs) / 1000); lastZoomTs = ts;
  const a = 1 - Math.exp(-dt / 0.09);
  let z = Math.exp(Math.log(state.zoom) + (Math.log(zoomWant) - Math.log(state.zoom)) * a);
  if (Math.abs(Math.log(z / zoomWant)) < 0.004) z = zoomWant;
  if (hw) { state.zoom = z; if (ts - lastHwSend > 40 || z === zoomWant) { lastHwSend = ts; applyHwZoom(z); } } // 硬件变焦更细更频繁地下发
  else { // 只在当前镜头内做数码变焦，松手后再决定要不要换镜头
    const base = state.lens === 'ultra' ? 0.5 : state.lens === 'tele' ? teleX : 1;
    state.dzoom = Math.max(1, z / base); state.zoom = base * state.dzoom;
  }
  renderLenses();
  if (z !== zoomWant) zoomLoop = requestAnimationFrame(zoomTick); else zoomWant = null;
}

// 变焦转盘：按住倍数按钮左右拖，或双指缩放时出现
let dialOn = false, dialHide = 0;
function showDial(on) {
  clearTimeout(dialHide);
  if (on) { dialOn = true; $('dial').hidden = false; $('lenses').classList.add('dialing'); drawDial(); }
  else dialHide = setTimeout(() => { dialOn = false; $('dial').hidden = true; $('lenses').classList.remove('dialing'); }, 900);
}
function drawDial() {
  if (!dialOn) return;
  const cv = $('dial'), dpr = Math.min(2, devicePixelRatio || 1), W = cv.clientWidth, H = cv.clientHeight;
  if (cv.width !== Math.round(W * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
  const x = cv.getContext('2d'); x.setTransform(dpr, 0, 0, dpr, 0, 0); x.clearRect(0, 0, W, H);
  const cx = W / 2, R = W * 0.72, cy = R + 40; // 大圆弧，只露出顶部
  x.fillStyle = 'rgba(15,15,14,0.55)'; x.beginPath(); x.arc(cx, cy, R + 8, 0, Math.PI * 2); x.fill();
  const span = 0.36; // 每个 2 倍对应的弧度
  const ang = (z) => -Math.PI / 2 + (Math.log2(z) - Math.log2(state.zoom)) * span;
  x.lineCap = 'round';
  for (let lz = Math.log2(minZoom()); lz <= Math.log2(MAX_ZOOM) + 1e-6; lz += 0.1) {
    const z = Math.pow(2, lz), a = ang(z); if (a < -Math.PI * 0.95 || a > -Math.PI * 0.05) continue;
    const major = [0.5, 1, 2, 5, 10, 25].some((m) => Math.abs(m - z) / m < 0.035);
    const len = major ? 14 : 7;
    x.strokeStyle = major ? 'rgba(255,255,255,0.95)' : 'rgba(255,255,255,0.45)'; x.lineWidth = major ? 2 : 1;
    x.beginPath(); x.moveTo(cx + Math.cos(a) * R, cy + Math.sin(a) * R); x.lineTo(cx + Math.cos(a) * (R - len), cy + Math.sin(a) * (R - len)); x.stroke();
  }
  x.fillStyle = '#fff'; x.font = '600 12px -apple-system, sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
  for (const m of [0.5, 1, 2, 5, 10, 25]) {
    if (m < minZoom() - 1e-6) continue; const a = ang(m); if (a < -Math.PI * 0.95 || a > -Math.PI * 0.05) continue;
    x.fillText(m < 1 ? '.5' : String(m), cx + Math.cos(a) * (R - 28), cy + Math.sin(a) * (R - 28));
  }
  // 中间指针和当前倍数
  x.fillStyle = '#ffd25a'; x.beginPath(); x.moveTo(cx - 6, cy - R - 2); x.lineTo(cx + 6, cy - R - 2); x.lineTo(cx, cy - R + 8); x.fill();
  x.font = '700 14px -apple-system, sans-serif'; x.fillText(fmtZ(state.zoom) + '×', cx, cy - R - 14);
}
let lensDrag = null;
function onLensDown(e) {
  e.stopPropagation();
  lensDrag = { x: e.clientX, z: state.zoom, moved: false, btn: e.target.closest('button'), timer: setTimeout(() => { if (lensDrag) { lensDrag.moved = true; showDial(true); } }, 350) };
  $('lenses').setPointerCapture(e.pointerId);
}
function onLensMove(e) {
  if (!lensDrag) return;
  const dx = e.clientX - lensDrag.x;
  if (!lensDrag.moved && Math.abs(dx) > 8) { lensDrag.moved = true; showDial(true); }
  if (lensDrag.moved) liveZoom(lensDrag.z * Math.pow(2, -dx / 70)); // 往左拖放大，往右拖缩小
}
function onLensUp(e) {
  if (!lensDrag) return; clearTimeout(lensDrag.timer);
  const d = lensDrag; lensDrag = null;
  if (d.moved) { showDial(false); if (!hw) setZoom(state.zoom); else applyHwZoom(state.zoom); }
  else if (d.btn) animateZoom(+d.btn.dataset.z); // 点按钮：平滑切到这个倍数（再点一次当前按钮会回到整数倍）
}
let hwPending = null, hwBusy = false;
// 硬件变焦每次下发都要几十毫秒才生效，拖转盘时画面会一顿一顿：
// 记下"画面里实际已经生效的硬件倍数"，和目标倍数之间的差用数码裁剪每帧补上，看起来就是连续的。
// 拖动时硬件故意比目标少放大一点（留出余量），往回缩时也有数码可补；松手后再精确对齐。
let hwApplied = 1, hwAppliedNext = null, hwAppliedWait = 0;
function hwDigital() { return hw ? Math.max(1, state.zoom / (hw.max / hw.scale)) : state.dzoom; } // 只有超过硬件上限的部分才用数码（之前的'数码补帧'和硬件生效时间对不上，反而更跳，已撤掉）
function applyHwZoom(z, lead) {
  // 显示倍数 → 硬件变焦值（按 hw.scale 换算）
  const want = Math.max(hw.min, Math.min(hw.max, (z / (lead || 1)) * hw.scale));
  state.dzoom = 1;
  hwPending = want; if (hwBusy) return Promise.resolve();
  hwBusy = true;
  const run = () => { const v = hwPending; hwPending = null;
    return stream.getVideoTracks()[0].applyConstraints({ advanced: [{ zoom: v }] }).catch(() => {}).then(() => { if (hasRVFC) { hwAppliedNext = v; hwAppliedWait = 0; } else hwApplied = v; if (hwPending != null) return run(); hwBusy = false; }); };
  return run();
}
async function setZoom(z) {
  manualZoomAt = performance.now(); if (plan) plan.framed = true; resetFrame(false);
  z = Math.min(MAX_ZOOM, z);
  if (hw) { state.zoom = Math.max(hw.min / hw.scale, z); await applyHwZoom(state.zoom); renderLenses(); return; }
  const prevLens = state.lens;
  if (state.facing === 'environment' && z < 1 && lenses.ultra) { state.lens = 'ultra'; state.dzoom = z / 0.5; }
  else if (state.facing === 'environment' && lenses.tele && z >= teleX) { state.lens = 'tele'; state.dzoom = z / teleX; }
  else { state.lens = 'wide'; z = Math.max(1, z); state.dzoom = z; }
  state.zoom = z;
  if (state.lens !== prevLens) { try { await openCamera(); } catch (e) { toast(e.message); } }
  renderLenses();
}
function setTorch(on) {
  if (!stream || !torchOK) return Promise.resolve();
  return stream.getVideoTracks()[0].applyConstraints({ advanced: [{ torch: on }] }).catch(() => {});
}
let toastTimer = 0;
function toast(msg) { const el = $('toast'); el.textContent = msg; el.hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { el.hidden = true; }, 2200); }
const FLASH_MODES = ['off', 'on', 'torch'];
function syncTopBar() {
  $('btnFlash').classList.toggle('off', state.flash === 'off');
  $('btnFlash').setAttribute('aria-pressed', String(state.flash !== 'off'));
  $('flashBadge').textContent = state.flash === 'torch' ? (lang === 'en' ? 'ON' : '常亮') : state.flash === 'on' ? (lang === 'en' ? 'A' : '拍') : '';
  $('timerBadge').textContent = state.timer ? state.timer + 's' : '';
  $('btnTimer').setAttribute('aria-pressed', String(!!state.timer));
  $('tvRatio').textContent = state.ratio === 'full' ? t('full') : state.ratio;
  syncTools();
}
// 工具栏：右上角小字显示当前值；点开在上方出现调节条
const fmtSigned = (v) => (Math.abs(v) < 0.05 ? '' : (v > 0 ? '+' : '−') + Math.abs(v).toFixed(1));
function syncTools() {
  const mk = { auto: 'AI', thirds: '⅓', center: '◎', off: '' };
  $('tvMode').textContent = mk[state.mode] ?? '';
  $('tvEv').textContent = fmtSigned(state.ev); $('evSlider').value = state.ev;
  $('tvWb').textContent = fmtSigned(state.wb); $('wbSlider').value = state.wb;
}
function openTool(name) {
  const tp = $('toolPanel'), open = tp.dataset.open === name && !tp.hidden ? '' : name;
  tp.dataset.open = open; tp.hidden = !open;
  document.querySelectorAll('.tool[data-tool]').forEach((b) => b.setAttribute('aria-expanded', String(b.dataset.tool === open)));
  $('btnFilter').setAttribute('aria-expanded', String(open === 'filter'));
}
// 构图：点一下直接切换 AI 自动 → 三分法 → 居中 → 关，不弹出调节条
function cycleMode() {
  const order = ['auto', 'off'], next = order[(order.indexOf(state.mode) + 1) % order.length];
  document.querySelector(`.modes button[data-mode="${next}"]`).click();
  toast(t({ auto: 'modeAuto', thirds: 'modeThirds', center: 'modeCenter', off: 'modeOff' }[next]));
  if (!$('toolPanel').hidden) openTool('');
}
function syncFilterDot() { try { const c = $('filterDot').getContext('2d'), sw = $('filters').children[state.preset].firstChild; c.clearRect(0, 0, 100, 100); c.drawImage(sw, 0, 0, 100, 100); } catch (e) {} }
let countdown = null;
function shoot() {
  if (countdown) { clearInterval(countdown.iv); countdown = null; $('countdown').hidden = true; return; } // 倒计时中再按一次取消
  if (!state.timer) return fireShot();
  let n = state.timer; const el = $('countdown'); el.textContent = n; el.hidden = false;
  countdown = { iv: setInterval(() => { n--; if (n <= 0) { clearInterval(countdown.iv); countdown = null; el.hidden = true; fireShot(); } else el.textContent = n; }, 1000) };
}
async function fireShot() {
  if (state.flash === 'on') {
    if (state.facing === 'user') { // 前摄：用白屏补光
      const fl = $('flash'); fl.style.transition = 'none'; fl.style.opacity = '1';
      await new Promise((r) => setTimeout(r, 350)); await capture(); fl.style.transition = 'opacity .3s'; fl.style.opacity = '0'; return;
    }
    if (torchOK) { await setTorch(true); await new Promise((r) => setTimeout(r, 700)); await capture(); setTorch(false); return; }
  }
  capture();
}
// 双指缩放
let pinch = null, pinchedAt = 0;
// 单指在取景上上下滑：调曝光（横拿时按用户的上下）
let evDrag = null, evDragAt = 0, evHide = 0;
function showEv() {
  const el = $('evBadge'); clearTimeout(evHide); el.hidden = false;
  el.textContent = '☀ ' + (state.ev > 0 ? '+' : state.ev < 0 ? '−' : '±') + Math.abs(state.ev).toFixed(1);
  el.classList.toggle('on', Math.abs(state.ev) > 0.05); syncTools();
  if (!evDrag) evHide = setTimeout(() => { if (Math.abs(state.ev) < 0.05) el.hidden = true; }, 1500);
}
function onTouchStart(e) {
  if (e.touches.length === 1 && !e.target.closest('#lenses, #planbar, #aiPanel, #engine, #evBadge, .modesrow')) { const t0 = e.touches[0]; evDrag = { x: t0.clientX, y: t0.clientY, ev: state.ev, on: false }; }
  else evDrag = null;
  if (e.touches.length === 2) { const [a, b] = e.touches; pinch = { d: Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY), z: state.dzoom, zz: state.zoom }; } }
function onTouchMove(e) {
  if (evDrag && e.touches.length === 1) {
    const t0 = e.touches[0], dx = t0.clientX - evDrag.x, dy = t0.clientY - evDrag.y, o = userOri();
    const up = o === 90 ? dx : o === -90 ? -dx : -dy, side = o ? dy : dx; // 用户方向的"往上"距离
    if (!evDrag.on && Math.abs(up) > 14 && Math.abs(up) > Math.abs(side) * 1.5) evDrag.on = true;
    if (evDrag.on) { e.preventDefault(); state.ev = Math.max(-2, Math.min(2, Math.round((evDrag.ev + up / 120) * 10) / 10)); evDragAt = performance.now(); newVideoFrame = true; showEv(); }
    return;
  }
  if (!pinch || e.touches.length !== 2) return; e.preventDefault();
  const [a, b] = e.touches; const d = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
  showDial(true); liveZoom(pinch.zz * d / pinch.d);
}
function onTouchEnd(e) { if (evDrag) { if (evDrag.on) { evDragAt = performance.now(); evDrag = null; showEv(); } evDrag = null; } if (pinch && e.touches.length < 2) { pinch = null; pinchedAt = performance.now(); showDial(false); if (!hw) setZoom(state.zoom); else applyHwZoom(state.zoom); } }

// 取景画布按视频比例完整显示（所见即所拍）
const stage = $('stage'), viewCv = $('view'), ov = $('overlay'), octx = ov.getContext('2d');
let box = { x: 0, y: 0, w: 1, h: 1 };
function layout() {
  const sr = srcRect(), vw = sr.sw, vh = sr.sh;
  const sw = stage.clientWidth, sh = stage.clientHeight;
  // 竖屏时取景永远铺满屏幕宽度（左右不留白边），太高就上下略裁；Safari 横屏时完整放进去
  const s = pageLandscape() ? Math.min(sw / vw, sh / vh) : sw / vw;
  box = { w: vw * s, h: vh * s }; box.x = (sw - box.w) / 2; box.y = (sh - box.h) / 2;
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  for (const c of [viewCv, ov]) {
    Object.assign(c.style, { left: box.x + 'px', top: box.y + 'px', width: box.w + 'px', height: box.h + 'px' });
    // 取景画面不需要超过 1.5 倍像素，也不超过相机本身的分辨率
    const d = c === viewCv ? Math.max(1, Math.min(1.6, window.devicePixelRatio || 1, vw / box.w)) : dpr; // 取景最多 1.6 倍像素，保流畅
    c.width = Math.round(box.w * d); c.height = Math.round(box.h * d);
  }
  placeHud();
}
addEventListener('resize', () => { requestAnimationFrame(() => { applyOri(); layout(); }); setTimeout(layout, 300); });

// ---------- 横拿手机 ----------
// 用重力判断手机朝向：ori = 0 竖拿，90 = 向左横（左边朝下），-90 = 向右横。
// 页面本身保持竖屏（和系统相机一样），只把按钮、提示转过来，拍出的照片自动转成横向
let ori = 0, oriCand = 0, oriSince = 0, gSign = 1, gVotes = 0, gTally = 0;
const pageLandscape = () => innerWidth > innerHeight;
function placeHud() {
  const h = $('hud'); if (!box) return;
  const r = pageLandscape() ? 0 : ori;
  Object.assign(h.style, { left: box.x + box.w / 2 + 'px', top: box.y + box.h / 2 + 'px', width: (r ? box.h : box.w) + 'px', height: (r ? box.w : box.h) + 'px' });
}
function applyOri() {
  const r = pageLandscape() ? 0 : ori; // Safari 自己转了屏，就不用再转按钮
  document.documentElement.style.setProperty('--rot', r + 'deg');
  placeHud();
}
function trackOri(g) {
  // 开头几次读数里竖拿手机时 y 轴的符号，用来校准不同浏览器的重力方向
  // 只要 y 轴明显占主导就投票（拿着手机微微后仰也算），多数决定符号
  if (gVotes < 30 && Math.abs(g.y) > 4 && Math.abs(g.y) > 2 * Math.abs(g.x)) { gVotes++; gTally += Math.sign(g.y); if (gVotes >= 8) gSign = gTally >= 0 ? 1 : -1; }
  if (Math.abs(g.z) > 8) return; // 平放时保持原来的朝向
  const a = Math.atan2(g.x * gSign, g.y * gSign) * 180 / Math.PI;
  let c = oriCand;
  if (Math.abs(a) < 35 || Math.abs(a) > 145) c = 0; else if (Math.abs(a - 90) < 35) c = 90; else if (Math.abs(a + 90) < 35) c = -90;
  const now = performance.now();
  if (c !== oriCand) { oriCand = c; oriSince = now; }
  if (c !== ori && now - oriSince > 250) { ori = c; applyOri(); if (plan) { plan = null; fgoal = null; } }
}
// 屏幕坐标 ↔ 用户看到的方向（横拿时用户的"上"是屏幕的一侧）
const userOri = () => (pageLandscape() ? 0 : ori);
function toUser(x, y) { const o = userOri(); return o === 90 ? [y, 1 - x] : o === -90 ? [1 - y, x] : [x, y]; }
function toScreen(x, y) { const o = userOri(); return o === 90 ? [1 - y, x] : o === -90 ? [y, 1 - x] : [x, y]; }
// 照片按拍摄时的朝向转正
function rotCanvas(cv, o) {
  if (!o) return cv;
  const out = document.createElement('canvas'); out.width = cv.height; out.height = cv.width;
  const x = out.getContext('2d');
  if (o === 90) { x.translate(0, cv.width); x.rotate(-Math.PI / 2); } else { x.translate(cv.height, 0); x.rotate(Math.PI / 2); }
  x.drawImage(cv, 0, 0); cv.width = 0; cv.height = 0;
  return out;
}

// ---------- 水平仪 ----------
let tilt = null; // 偏离水平的角度（度），null 表示不可用
function onMotion(e) {
  const g = e.accelerationIncludingGravity; if (!g || g.x == null) return;
  trackOri(g);
  if (Math.abs(g.z) > 8.6) { tilt = null; return; } // 手机平放时水平仪没有意义
  const a = Math.atan2(g.x, g.y) * 180 / Math.PI;
  let dev = a - Math.round(a / 90) * 90;
  tilt = tilt == null ? dev : tilt * 0.8 + dev * 0.2;
}
let motionOn = false;
async function enableMotion() {
  if (motionOn) return;
  try {
    if (typeof DeviceMotionEvent !== 'undefined' && typeof DeviceMotionEvent.requestPermission === 'function') {
      const r = await DeviceMotionEvent.requestPermission(); if (r !== 'granted') return;
    }
    motionOn = true; addEventListener('devicemotion', onMotion);
  } catch (e) { /* 拒绝或不支持时不显示水平仪 */ }
}

// ---------- 主体识别 ----------
// AI 模型在后台线程（detect-worker.js）里跑；主线程只负责把缩小的画面送过去
let useVFrame = null, bitmapResize = null, worker = null, workerReady = false, workerBusy = false, detInterval = 120, lastSent = 0, frameId = 0;
let aiFaces = [], aiObjs = []; // worker 最近的识别候选（视频归一化坐标，未镜像）
let aiOk = false; // AI 模型可用
const stillWaiters = new Map();
const detCv = document.createElement('canvas');
const detCtx = detCv.getContext('2d');
let loadTries = 0, loadErr = '', workerSentAt = 0;
function showEngine() { $('engine').textContent = t('engine') + t(engineKey) + (engineKey === 'engSal' && loadErr ? ` (${loadErr})` : ''); }
function killWorker() { for (const done of stillWaiters.values()) done([]); stillWaiters.clear(); if (worker) { try { worker.terminate(); } catch (e) {} } worker = null; workerReady = false; workerBusy = false; }
// 加载失败（网络慢、手机内存紧张、切到后台被系统回收）时自动重试，不再永久退回简易识别
function workerFailed(msg) {
  console.warn('AI 识别出错', msg);
  loadErr = String(msg || '').slice(0, 40);
  if (!mainThreadAI && /document|OffscreenCanvas|importScripts/i.test(String(msg))) { mainThreadAI = true; loadTries = 0; }
  killWorker(); aiOk = false; aiFaces = []; aiObjs = [];
  if (loadTries < 4) { engineKey = 'engLoading'; showEngine(); $('engine').hidden = false; setTimeout(loadModels, 1500 * loadTries); }
  else { engineKey = 'engSal'; showEngine(); $('engine').hidden = false; }
}
// 有些 App 内置浏览器（比如 Instagram 里打开）的后台线程缺功能，MediaPipe 会报 "document" 错误：
// 这时把同一份识别代码放到主线程跑，接口和后台线程一样
let mainThreadAI = false;
function makeMainThreadWorker() {
  const fake = { onmessage: null, onerror: null, terminate() { fake.dead = true; } };
  const base = new URL('./detect-worker.js', location.href).href;
  const scope = { location: { href: base } };
  const post = (m) => { if (!fake.dead && fake.onmessage) setTimeout(() => fake.onmessage({ data: m }), 0); };
  // 识别代码里的 self / postMessage / importScripts 换成主线程版本；MediaPipe 本身照常在主线程（有 document）里加载
  function importS(url) {
    const x = new XMLHttpRequest(); x.open('GET', new URL(url, base).href, false); x.send();
    const mod = { exports: scope.exports }; new Function('exports', 'module', x.responseText)(mod.exports, mod);
    Object.assign(scope.exports, mod.exports);
  }
  fetch(base).then((r) => r.text()).then((code) => { new Function('self', 'postMessage', 'importScripts', code)(scope, post, importS); })
    .catch((e) => fake.onerror && fake.onerror({ message: String(e) }));
  fake.postMessage = (m) => { if (fake.dead) return; setTimeout(() => { try { scope.onmessage && scope.onmessage({ data: m }); } catch (e) { post({ type: 'error', message: String(e) }); } }, 0); };
  return fake;
}
function loadModels() {
  if (worker) return;
  loadTries++;
  try { worker = mainThreadAI ? makeMainThreadWorker() : new Worker('./detect-worker.js'); } catch (e) { workerFailed(e.message); return; }
  worker.onmessage = (e) => {
    const m = e.data;
    if (m.type === 'ready') {
      workerReady = true; aiOk = true; loadErr = '';
      engineKey = m.stage === 'face' ? 'engFaceLoading' : m.stage === 'faceOnly' ? 'engFace' : 'engBoth';
      showEngine();
      if (m.stage !== 'face') { loadTries = 0; setTimeout(() => { if (aiOk) $('engine').hidden = true; }, 3000); } // 加载完成后收起
    } else if (m.type === 'result' && stillWaiters.has(m.id)) {
      const done = stillWaiters.get(m.id); stillWaiters.delete(m.id);
      done(m.res ? m.res.faces.concat(m.res.objs || []) : []);
    } else if (m.type === 'result') {
      workerBusy = false;
      if (m.vfErr) useVFrame = false; // 后台线程处理不了 VideoFrame，退回老办法
      if (m.res && m.id > ignoreUpTo) { aiFaces = m.res.faces; if (m.res.objs) aiObjs = m.res.objs; }
      detInterval = Math.min(700, Math.max(mainThreadAI ? 600 : 220, m.ms * 2.2)); // 识别约每秒 3–4 次就够（框是缓动的），手机越忙越慢
    } else if (m.type === 'error') workerFailed(m.message);
  };
  worker.onerror = (e) => { e.preventDefault && e.preventDefault(); workerFailed(e.message || 'worker'); };
}
// 点左下角的识别标签可以手动重试
$('engine').addEventListener('click', () => { if (engineKey === 'engSal') { loadTries = 0; loadModels(); } });
async function sendFrame(ts) {
  // 后台线程 3 秒没回应（比如切出去再回来被系统挂掉）就重启它
  if (worker && workerBusy && ts - workerSentAt > 3000) { workerFailed('timeout'); return; }
  if (!worker || !workerReady || workerBusy || ts - lastSent < detInterval * (okLatched ? 1.6 : 1)) return; // 已对齐时再放慢
  const vw = video.videoWidth, vh = video.videoHeight; if (!vw) return;
  lastSent = ts; workerSentAt = ts; workerBusy = true;
  try {
    const r = srcRect(), k = 512 / Math.max(r.sw, r.sh);
    const w = Math.round(r.sw * k), h = Math.round(r.sh * k);
    // 最省的方式：把相机原始画面（VideoFrame）直接交给后台线程，裁剪缩小都在那边做，取景画面不受影响
    if (useVFrame !== false && !mainThreadAI && typeof VideoFrame === 'function') {
      try {
        const vf = new VideoFrame(video, { timestamp: Math.round(ts * 1000) });
        if ((vf.displayWidth > vf.displayHeight) !== (video.videoWidth > video.videoHeight)) { vf.close(); throw new Error('rotated'); } // 方向和画面不一致就不用这条路
        const sx = vf.displayWidth / video.videoWidth, sy = vf.displayHeight / video.videoHeight;
        worker.postMessage({ type: 'frame', id: ++frameId, vframe: vf, crop: { x: Math.round(r.sx * sx), y: Math.round(r.sy * sy), w: Math.round(r.sw * sx), h: Math.round(r.sh * sy) }, size: { w, h }, hasFace: aiFaces.length > 0 }, [vf]);
        useVFrame = true; return;
      } catch (e) { useVFrame = false; }
    }
    let bitmap = null;
    // 能直接让浏览器裁剪缩小就不经过画布（省一次主线程绘制）
    if (bitmapResize !== false) { try { bitmap = await createImageBitmap(video, r.sx, r.sy, r.sw, r.sh, { resizeWidth: w, resizeHeight: h, resizeQuality: 'low' }); bitmapResize = bitmap.width === w; if (!bitmapResize) { bitmap.close(); bitmap = null; } } catch (e) { bitmapResize = false; } }
    if (!bitmap) {
      if (detCv.width !== w || detCv.height !== h) { detCv.width = w; detCv.height = h; }
      detCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, w, h);
      bitmap = await createImageBitmap(detCv);
    }
    worker.postMessage({ type: 'frame', id: ++frameId, bitmap, hasFace: aiFaces.length > 0 }, [bitmap]);
  } catch (e) { workerBusy = false; }
}

const labelName = (k) => (k === 'locked' ? t('locked') : lang === 'zh' ? (I18N.zh.labels[k] || (k === 'face' ? '人脸' : k === 'subject' ? '主体' : k === 'group' ? '合影' : k)) : k);
const COL = { accent: '#e07a52', ok: '#4fd17f' }; // 画在照片上的颜色，两种主题下都清楚
const IGNORE = new Set(['dining table', 'bed', 'couch', 'tv', 'refrigerator', 'oven', 'sink', 'toilet']);
const salCv = document.createElement('canvas'); salCv.width = 48; salCv.height = 48;
const salCtx = salCv.getContext('2d', { willReadFrequently: true });

function saliency() {
  // 颜色与平均色差异越大越显著，叠加中心权重；取最显著 12% 像素的范围
  const r = srcRect(), W = 48, H = Math.max(16, Math.round(48 * r.sh / r.sw));
  salCv.height = H; salCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, W, H);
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
  if (sorted[0] < 45) return null; // 画面太平（白墙、纯色桌面），没有明显主体就不乱给建议
  let sx = 0, sy = 0, sw = 0, x0 = W, x1 = 0, y0 = H, y1 = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const v = s[y * W + x]; if (v < th) continue;
    sx += x * v; sy += y * v; sw += v; x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
  }
  if (!sw) return null;
  const cx = sx / sw / W, cy = sy / sw / H;
  return { cx, cy, w: (x1 - x0 + 1) / W, h: (y1 - y0 + 1) / H, label: 'subject', kind: 'sal' };
}

let lastSal = 0, salCache = null, salMiss = 0, salSeen = 0;
const mk = (b, extra) => ({ cx: b.x + b.w / 2, cy: b.y + b.h / 2, w: b.w, h: b.h, box: { x: b.x, y: b.y, w: b.w, h: b.h }, ...extra });
function candidates() {
  const mir = state.facing === 'user';
  const list = aiFaces.concat(aiObjs).map((d) => mk({ x: mir ? 1 - d.x - d.w : d.x, y: d.y, w: d.w, h: d.h }, { label: d.label, kind: d.kind, score: d.score }));
  // 两张以上差不多大的人脸：当作合影，把整组当一个主体
  const faces = list.filter((c) => c.kind === 'face');
  if (faces.length >= 2) {
    const maxA = Math.max(...faces.map((f) => f.w * f.h)), grp = faces.filter((f) => f.w * f.h > maxA * 0.35);
    if (grp.length >= 2) {
      const x0 = Math.min(...grp.map((f) => f.box.x)), y0 = Math.min(...grp.map((f) => f.box.y));
      const x1 = Math.max(...grp.map((f) => f.box.x + f.box.w)), y1 = Math.max(...grp.map((f) => f.box.y + f.box.h));
      list.push(mk({ x: x0, y: y0, w: x1 - x0, h: y1 - y0 }, { label: 'group', kind: 'group', score: 1 }));
    }
  }
  return list;
}
const near = (a, b) => Math.hypot(a.cx - b.cx, a.cy - b.cy);
function weight(c) {
  const area = c.w * c.h, dx = c.cx - 0.5, dy = c.cy - 0.5;
  const kindW = c.kind === 'group' ? 6 : c.kind === 'face' ? (area > 0.003 ? 3 : 1.2) : c.kind === 'person' ? 1.6 : 1;
  return kindW * c.score * Math.sqrt(area) * (1 - 0.7 * (dx * dx + dy * dy));
}

// ---- 点选主体后的跟踪 ----
// lock.mode = 'det'：跟着同类识别框走；'track'：画面里没有识别框时，用小图模板匹配跟踪
let lock = null;
const trCv = document.createElement('canvas'), trCtx = trCv.getContext('2d', { willReadFrequently: true });
const TR_W = 96, TPL = 12, SR = 9;
function grayFrame() {
  const r = srcRect(), h = Math.round(TR_W * r.sh / r.sw);
  if (trCv.width !== TR_W || trCv.height !== h) { trCv.width = TR_W; trCv.height = h; }
  trCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, TR_W, h);
  const d = trCtx.getImageData(0, 0, TR_W, h).data, g = new Float32Array(TR_W * h);
  for (let i = 0; i < g.length; i++) g[i] = d[i * 4] * 0.3 + d[i * 4 + 1] * 0.59 + d[i * 4 + 2] * 0.11;
  if (state.facing === 'user') for (let y = 0; y < h; y++) g.subarray(y * TR_W, y * TR_W + TR_W).reverse();
  return { g, w: TR_W, h };
}
function cutTpl(f, px, py) {
  const t = new Float32Array(TPL * TPL); let m = 0;
  for (let y = 0; y < TPL; y++) for (let x = 0; x < TPL; x++) { const v = f.g[(py + y) * f.w + px + x]; t[y * TPL + x] = v; m += v; }
  m /= t.length; for (let i = 0; i < t.length; i++) t[i] -= m;
  return t;
}
function startTrack(cx, cy, w, h, auto, label, kind) {
  const f = grayFrame();
  const px = Math.max(0, Math.min(f.w - TPL, Math.round(cx * f.w - TPL / 2))), py = Math.max(0, Math.min(f.h - TPL, Math.round(cy * f.h - TPL / 2)));
  lock = { mode: 'track', tpl: cutTpl(f, px, py), px, py, w, h, lost: 0, cx, cy, auto, label, kind };
}
function stepTrack() {
  const f = grayFrame(); let best = Infinity, bx = lock.px, by = lock.py;
  for (let oy = -SR; oy <= SR; oy++) for (let ox = -SR; ox <= SR; ox++) {
    const px = lock.px + ox, py = lock.py + oy; if (px < 0 || py < 0 || px > f.w - TPL || py > f.h - TPL) continue;
    let m = 0; for (let y = 0; y < TPL; y++) for (let x = 0; x < TPL; x++) m += f.g[(py + y) * f.w + px + x];
    m /= TPL * TPL; let sad = 0;
    for (let y = 0; y < TPL; y++) for (let x = 0; x < TPL; x++) sad += Math.abs(f.g[(py + y) * f.w + px + x] - m - lock.tpl[y * TPL + x]);
    sad += (ox * ox + oy * oy) * 2; // 偏向小幅移动
    if (sad < best) { best = sad; bx = px; by = py; }
  }
  if (best / (TPL * TPL) > 28) { if (++lock.lost > 15) lock = null; return; }
  lock.lost = 0; lock.px = bx; lock.py = by;
  const nt = cutTpl(f, bx, by); for (let i = 0; i < nt.length; i++) lock.tpl[i] = lock.tpl[i] * 0.9 + nt[i] * 0.1;
  lock.cx = (bx + TPL / 2) / f.w; lock.cy = (by + TPL / 2) / f.h;
}

let pending = null, pendingN = 0, stableN = 0, trackTick = 0;
function detect(ts) {
  const cands = candidates();
  if (lock) {
    if (lock.mode === 'det') {
      let best = null, bd = 0.25;
      for (const c of cands) { const d = near(c, lock) * (c.label === lock.label ? 1 : 1.4); if (d < bd) { bd = d; best = c; } }
      if (best) { lock.cx = best.cx; lock.cy = best.cy; lock.w = best.w; lock.h = best.h; lock.lost = 0; return { ...best, label: lock.auto ? best.label : best.label, locked: !lock.auto }; }
      if (++lock.lost > 6) startTrack(lock.cx, lock.cy, lock.w, lock.h, lock.auto, lock.label, lock.kind); else return subject;
    }
    if (lock && lock.mode === 'track') {
      if ((trackTick = (trackTick + 1) % 2) === 0) stepTrack(); // 画面跟踪要读像素，隔一次做一次，减少取景卡顿
      if (lock) { const back = cands.find((c) => near(c, lock) < 0.12); if (back) { lock = { mode: 'det', auto: lock.auto, label: back.label, kind: back.kind, cx: back.cx, cy: back.cy, w: back.w, h: back.h, lost: 0 }; return { ...back, locked: !lock.auto }; } }
      if (lock) return mk({ x: lock.cx - lock.w / 2, y: lock.cy - lock.h / 2, w: lock.w, h: lock.h }, { label: lock.auto ? lock.label : 'locked', kind: lock.kind || 'lock', locked: !lock.auto });
      return null;
    }
  }
  if (cands.length) {
    // 防抖：当前主体加分；换主体需要连续 3 次胜出
    let best = null, bw = 0, cur = null;
    for (const c of cands) {
      const same = subject && subject.label === c.label && near(c, subject) < 0.15;
      if (same && (!cur || near(c, subject) < near(cur, subject))) cur = c;
      const w = weight(c) * (same ? 1.8 : 1);
      if (w > bw) { bw = w; best = c; }
    }
    let res;
    if (!subject || best === cur) { pending = null; res = best; }
    else {
      if (pending && near(pending, best) < 0.15) pendingN++; else { pending = best; pendingN = 1; }
      if (pendingN >= 4 || !cur) { pending = null; res = best; } else res = cur;
    }
    // 同一个主体稳定约半秒后自动咬住它，调整构图时不会再跳到别的东西
    if (subject && near(res, subject) < 0.12) stableN++; else stableN = 0;
    if (stableN >= 6) { lock = { mode: 'det', auto: true, label: res.label, kind: res.kind, cx: res.cx, cy: res.cy, w: res.w, h: res.h, lost: 0 }; stableN = 0; }
    return res;
  }
  if (aiOk) return null; // AI 正常但没找到主体：不乱框，提示用户点选
  if (ts - lastSal > 200) {
    lastSal = ts; const r = saliency();
    // 简易识别噪声大：太大的区域不算主体，并做平滑，连续 2 次都看到才出框
    if (!r || r.w * r.h > 0.55) { salMiss++; if (salMiss > 3) { salCache = null; salSeen = 0; } }
    else {
      salMiss = 0; salSeen++;
      if (salCache && near(r, salCache) < 0.3) for (const k of ['cx', 'cy', 'w', 'h']) salCache[k] += (r[k] - salCache[k]) * 0.3;
      else salCache = r;
      salCache.box = { x: salCache.cx - salCache.w / 2, y: salCache.cy - salCache.h / 2, w: salCache.w, h: salCache.h };
    }
  }
  return salSeen >= 2 ? salCache : null;
}

// 点选主体：从点的位置往外找颜色相近的连通区域，估计这个东西有多大（而不是固定一个小方框）
function growRegion(x, y) {
  try {
    const r = srcRect(), W = 64, H = Math.max(16, Math.round(64 * r.sh / r.sw)), mir = state.facing === 'user';
    if (scCv.width !== W || scCv.height !== H) { scCv.width = W; scCv.height = H; }
    scCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, W, H); const d = scCtx.getImageData(0, 0, W, H).data;
    const px = (i) => { const xx = i % W, yy = (i / W) | 0, j = (yy * W + (mir ? W - 1 - xx : xx)) * 4; return [d[j] / 255, d[j + 1] / 255, d[j + 2] / 255]; };
    const s0 = Math.min(H - 1, (y * H) | 0) * W + Math.min(W - 1, (x * W) | 0);
    let m = px(s0), n = 1; const seen = new Uint8Array(W * H), q = [s0]; seen[s0] = 1;
    let x0 = W, x1 = 0, y0 = H, y1 = 0;
    while (q.length) {
      const i = q.pop(), xx = i % W, yy = (i / W) | 0;
      x0 = Math.min(x0, xx); x1 = Math.max(x1, xx); y0 = Math.min(y0, yy); y1 = Math.max(y1, yy);
      for (const j of [xx > 0 ? i - 1 : -1, xx < W - 1 ? i + 1 : -1, yy > 0 ? i - W : -1, yy < H - 1 ? i + W : -1]) {
        if (j < 0 || seen[j]) continue; const c = px(j);
        if (Math.hypot(c[0] - m[0], c[1] - m[1], c[2] - m[2]) < 0.14) { seen[j] = 1; q.push(j); n++; m = m.map((v, k) => v + (c[k] - v) / n); if (n > W * H * 0.35) return null; }
      }
    }
    const w = (x1 - x0 + 1) / W, h = (y1 - y0 + 1) / H; if (n < 6 || w * h > 0.5) return null;
    return { cx: (x0 + x1 + 1) / 2 / W, cy: (y0 + y1 + 1) / 2 / H, w: Math.max(0.08, w), h: Math.max(0.08, h) };
  } catch (e) { return null; }
}
function onTap(e) {
  if (performance.now() - evDragAt < 400) return;
  if (!$('toolPanel').hidden) { openTool(''); return; } // 点取景先收起调节条
  if (performance.now() - pinchedAt < 400 || e.target.closest('#lenses, #planbar, #aiPanel, .modesrow')) return;
  const r = ov.getBoundingClientRect();
  const x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
  if (x < 0 || y < 0 || x > 1 || y > 1 || state.mode === 'off' || state.cap === 'video' || state.facing === 'user') return;
  if (lock && !lock.auto && subject && subject.locked) {
    const b = subject.box; if (x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h) { lock = null; subject = null; return; }
  }
  let hit = null;
  for (const c of candidates()) { const b = c.box; if (x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h && (!hit || c.w * c.h < hit.w * hit.h)) hit = c; }
  if (hit) { lock = { mode: 'det', label: hit.label, cx: hit.cx, cy: hit.cy, w: hit.w, h: hit.h, lost: 0 }; subject = { ...hit, locked: true }; }
  else { const g = growRegion(x, y); if (g) startTrack(g.cx, g.cy, g.w, g.h); else { const s = 0.22, ar = box.w / box.h; startTrack(x, y, s, s * ar); } subject = null; }
  if (navigator.vibrate) navigator.vibrate(10);
}

// ---------- 构图规则 ----------
const ANIMALS = new Set(['cat', 'dog', 'bird', 'horse', 'sheep', 'cow', 'elephant', 'bear', 'zebra', 'giraffe']);
const VEHICLES = new Set(['car', 'bicycle', 'motorcycle', 'boat', 'bus', 'train', 'truck', 'airplane']);
const FOOD = new Set(['cup', 'bowl', 'cake', 'pizza', 'sandwich', 'donut', 'wine glass', 'bottle', 'banana', 'apple', 'orange', 'broccoli', 'hot dog', 'carrot', 'teddy bear', 'vase', 'potted plant', 'clock', 'book', 'cell phone', 'laptop']);
const THIRDS = [[1 / 3, 1 / 3], [2 / 3, 1 / 3], [1 / 3, 2 / 3], [2 / 3, 2 / 3]];
function chooseTarget(sub, mode) {
  if (!sub) return null;
  if (mode === 'center') return { x: 0.5, y: 0.5, rule: 'ruleCenter' };
  if (mode === 'auto') {
    // AI 自动：按主体类型选构图
    const side = sub.cx < 0.5 ? 1 / 3 : 2 / 3, big = sub.w > 0.55 || sub.h > 0.7, area = sub.w * sub.h;
    if (sub.kind === 'face') return { x: 0.5, y: 0.44, rule: 'ruleFace' };
    if (sub.kind === 'group') return { x: 0.5, y: 0.45, rule: 'ruleGroup' };
    if (big) return { x: 0.5, y: 0.5, rule: 'ruleBig' };
    if (sub.kind === 'person') {
      // 人物大：居中；人物小（远景）：放在三分线上，脚下留地面
      return sub.h > 0.45 ? { x: 0.5, y: 0.5, rule: 'rulePersonBig' } : { x: side, y: 0.55, rule: 'rulePerson' };
    }
    const k = sub.label;
    if (ANIMALS.has(k)) return { x: side, y: area > 0.12 ? 0.5 : 0.55, rule: 'ruleAnimal' };
    if (VEHICLES.has(k)) return { x: side, y: 0.6, rule: 'ruleVehicle' };
    if (FOOD.has(k)) return { x: 0.5, y: 0.5, rule: 'ruleFood' };
    if (sub.h / Math.max(0.01, sub.w) > 2.2) return { x: 0.5, y: 0.5, rule: 'ruleTall' };
    if (area > 0.15) return { x: 0.5, y: 0.5, rule: 'ruleCenter' };
    // 其余小主体：放到最近的三分点
  }
  let best = THIRDS[0], bd = 9;
  for (const t of THIRDS) { const d = (t[0] - sub.cx) ** 2 + (t[1] - sub.cy) ** 2; if (d < bd) { bd = d; best = t; } }
  return { x: best[0], y: best[1], rule: 'ruleThirds' };
}

// ---------- 主循环 ----------
let subject = null, target = null, lastDet = 0, alignedSince = 0, lastShot = 0, aligned = false;
function smooth(prev, next) {
  if (!next) return null; if (!prev || prev.label !== next.label || near(prev, next) > 0.25) return next;
  const k = 0.2, o = { ...next };
  for (const key of ['cx', 'cy', 'w', 'h']) { const d = next[key] - prev[key]; o[key] = Math.abs(d) < 0.006 ? prev[key] : prev[key] + d * k; }
  o.box = { x: o.cx - o.w / 2, y: o.cy - o.h / 2, w: o.w, h: o.h };
  return o;
}
let missCount = 0;
const hasRVFC = 'requestVideoFrameCallback' in HTMLVideoElement.prototype;
let newVideoFrame = true;
let lastVF = performance.now(), lastVT = -1, resumeAt = 0;
function onVideoFrame() { newVideoFrame = true; renderView(); // 新画面一到就立刻画，不等下一次屏幕刷新，延迟更低、节奏更稳
  lastVF = performance.now(); if (hwAppliedNext != null && ++hwAppliedWait >= 2) { hwApplied = hwAppliedNext; hwAppliedNext = null; } video.requestVideoFrameCallback(onVideoFrame); }
// 保存照片时弹出系统分享面板、切到别的 App 再回来，iOS 可能把相机画面暂停或停掉：检测到画面不动就自动恢复
async function resumeCamera(force) {
  const now = performance.now(); if (!stream || capturing || now - resumeAt < 2500) return; resumeAt = now;
  const tr = stream.getVideoTracks()[0];
  if (force || !tr || tr.readyState === 'ended' || tr.muted) { try { await openCamera(); } catch (e) {} lastVF = performance.now(); return; }
  try { await video.play(); } catch (e) {}
  if (hasRVFC) video.requestVideoFrameCallback(onVideoFrame);
  lastVF = performance.now();
  setTimeout(() => { if (performance.now() - lastVF > 1200) resumeCamera(true); }, 1500); // 还是不动就重开相机
}
function watchCamera(ts) {
  if (document.hidden || !$('review').hidden || !stream || capturing) return;
  if (!hasRVFC && video.currentTime !== lastVT) { lastVT = video.currentTime; lastVF = ts; }
  if (ts - lastVF > 1500) resumeCamera(false);
}
addEventListener('pageshow', () => resumeCamera(false));
document.addEventListener('visibilitychange', () => { if (!document.hidden) { lastVF = performance.now(); setTimeout(() => resumeCamera(false), 300); } });
if (hasRVFC) video.requestVideoFrameCallback(onVideoFrame);
let drewFlag = false;
function renderView() {
  if (!video.videoWidth || !viewCv.width || !view || hqHold) return;
  newVideoFrame = false; drewFlag = true; stabStep();
  const r = srcRect(), uv = viewUV(r); view.draw(video, r.sw, r.sh, state.facing === 'user', uv);
  if (rec) rec.gl.draw(video, rec.cv.width, rec.cv.height, state.facing === 'user', uv);
}
function frame(ts) {
  requestAnimationFrame(frame);
  if (!video.videoWidth) return;
  stepAf(ts); watchCamera(ts); // autoWB(ts) 暂停：第一版原片不做自动白平衡
  if (ignoreUpTo === Infinity && ts > reframeUntil) ignoreUpTo = frameId; // 画面动画结束：之后发出的识别结果才有效
  // 只在有新的相机画面时才重新渲染，省电也更流畅
  if (newVideoFrame || !hasRVFC) renderView();
  const drew = drewFlag; drewFlag = false;
  const aiOn = state.mode !== 'off' && state.cap !== 'video' && state.facing !== 'user'; // 录像模式不做 AI 构图
  if (aiOn && zoomWant == null && !dialOn) sendFrame(ts);
  const zooming = zoomWant != null || dialOn; // 变焦时暂停 AI 计算，让转盘跟手
  if (aiOn && !zooming && ts - lastDet > 100 && ts > reframeUntil) {
    lastDet = ts; const s = detect(ts);
    if (s) { missCount = 0; subject = { ...smooth(subject, s), locked: s.locked }; } else if (++missCount > 8) subject = null;
    updatePlan(ts);
  }
  if (!aiOn) { if (plan || afBase != null) resetFrame(state.cap !== 'video'); subject = null; target = null; lock = null; plan = null; fsm = null; fgoal = null; scene = null; feat = null; liveScore = null; aiRec = null; setPhase('analyze', ts); }
  if (state.histo && drew && !zooming && ts - lastHisto > 250) { lastHisto = ts; drawHisto(); }
  // 提示层：AI 构图开着时 30 帧就够顺（框本身是缓动的），关着时只在必要时画；变焦时让出时间给转盘
  if (ts - lastOverlay > (zooming ? 66 : aiOn ? 32 : 50)) { lastOverlay = ts; drawOverlay(ts); }
}
let lastOverlay = 0, lastHisto = 0;
// 直方图：从取景画面缩到 64×48 统计亮度（滤镜后的效果，画在右上角）
const hiCv = document.createElement('canvas'); hiCv.width = 64; hiCv.height = 48;
const hiCtx = hiCv.getContext('2d', { willReadFrequently: true });
function drawHisto() {
  const el = $('histo'); if (!viewCv.width) return; el.hidden = false;
  hiCtx.drawImage(viewCv, 0, 0, 64, 48);
  const d = hiCtx.getImageData(0, 0, 64, 48).data, bins = new Float32Array(48);
  for (let i = 0; i < d.length; i += 4) bins[Math.min(47, ((d[i] * 0.299 + d[i + 1] * 0.587 + d[i + 2] * 0.114) / 256 * 48) | 0)]++;
  const x = el.getContext('2d'), W = el.width, H = el.height, mx = Math.max(...bins) || 1;
  x.clearRect(0, 0, W, H); x.fillStyle = 'rgba(255,255,255,0.85)'; x.beginPath(); x.moveTo(0, H);
  for (let i = 0; i < 48; i++) x.lineTo(i / 47 * W, H - Math.sqrt(bins[i] / mx) * (H - 2));
  x.lineTo(W, H); x.closePath(); x.fill();
}

// ---------- AI 构图：建议取景框 ----------
// 思路：AI 根据主体给出几种推荐取景（特写 / 半身 / 三分…），把推荐取景画成一个跟着主体走的框，
// 用户移动手机让这个框和屏幕边缘重合即可。坐标都是相对取景画面的 0~1。
// ================= AI 构图 v3 =================
// ① 场景识别 → ② 构图分析 → ③ 审美评分 → ④ AR 实时引导 → ⑤ 参数和滤镜推荐
// 计算都在"用户视角"坐标里做（横拿手机时先把画面转正），画到屏幕上时再换回屏幕坐标
let plan = null, planLostAt = 0, fsm = null, fgoal = null, lastDraw = 0; // fgoal：目标取景框；fsm：画在屏幕上的框（缓慢追向目标）
let hintShown = '', hintCand = '', hintSince = 0, okLatched = false;
let feat = null, scene = null, sceneCand = '', sceneCandN = 0, lastScene = 0, liveScore = null, liveParts = null;
let aiRec = null, recCand = '', recCandN = 0;
const V = (name, tx, ty, fill, dim, anchor) => ({ name, tx, ty, fill, dim: dim || 'h', anchor: anchor || 'sub' });
const SC_W = 64;
const scCv = document.createElement('canvas'), scCtx = scCv.getContext('2d', { willReadFrequently: true });

// 把当前取景缩成 64 宽的小图，并转成用户视角（横拿时转 90°，前摄去镜像）
function sampleUser() {
  const r = srcRect(), sh = Math.max(16, Math.round(SC_W * r.sh / r.sw));
  if (scCv.width !== SC_W || scCv.height !== sh) { scCv.width = SC_W; scCv.height = sh; }
  scCtx.drawImage(video, r.sx, r.sy, r.sw, r.sh, 0, 0, SC_W, sh);
  const d = scCtx.getImageData(0, 0, SC_W, sh).data, o = userOri(), mir = state.facing === 'user';
  const W = o ? sh : SC_W, H = o ? SC_W : sh, n = W * H;
  const R = new Float32Array(n), G = new Float32Array(n), B = new Float32Array(n), L = new Float32Array(n);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    let [sx, sy] = toScreen((x + 0.5) / W, (y + 0.5) / H); if (mir) sx = 1 - sx;
    const j = (Math.min(sh - 1, (sy * sh) | 0) * SC_W + Math.min(SC_W - 1, (sx * SC_W) | 0)) * 4, i = y * W + x;
    R[i] = d[j] / 255; G[i] = d[j + 1] / 255; B[i] = d[j + 2] / 255; L[i] = 0.299 * R[i] + 0.587 * G[i] + 0.114 * B[i];
  }
  return { W, H, R, G, B, L };
}

// ① 场景识别：画面特征（天空、地平线、植物、竖直线条、对称、亮度、视觉重心）
function analyzeScene() {
  const { W, H, R, G, B, L } = sampleUser(), n = W * H;
  let mean = 0, green = 0, mr = 0, mg = 0, mb = 0;
  const S = new Float32Array(n), M = new Float32Array(n), GX = new Float32Array(n), GY = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const r = R[i], g = G[i], b = B[i], mx = Math.max(r, g, b), mn = Math.min(r, g, b);
    S[i] = mx > 0.02 ? (mx - mn) / mx : 0; mean += L[i]; mr += r; mg += g; mb += b;
    if (g > r * 1.05 && g > b && S[i] > 0.18 && L[i] > 0.08 && L[i] < 0.85) green++;
  }
  mean /= n; mr /= n; mg /= n; mb /= n; green /= n;
  let edge = 0;
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const i = y * W + x;
    const gx = (L[i - W + 1] + 2 * L[i + 1] + L[i + W + 1]) - (L[i - W - 1] + 2 * L[i - 1] + L[i + W - 1]);
    const gy = (L[i + W - 1] + 2 * L[i + W] + L[i + W + 1]) - (L[i - W - 1] + 2 * L[i - W] + L[i - W + 1]);
    GX[i] = gx; GY[i] = gy; M[i] = Math.hypot(gx, gy); edge += M[i];
  }
  edge /= n;
  // 天空：每一列从顶部往下连续"像天空"的像素（偏蓝，或很亮很淡，而且纹理少）
  const skyLike = (i) => M[i] < 0.25 && ((B[i] > R[i] * 1.02 && B[i] >= G[i] * 0.92 && L[i] > 0.38) || (L[i] > 0.75 && S[i] < 0.2));
  let sky = 0; const pts = [];
  for (let x = 0; x < W; x++) { let y = 0; while (y < H && skyLike(y * W + x)) y++; sky += y; if (y >= 2 && y <= H - 3) pts.push([(x + 0.5) / W, y / H]); }
  sky /= n;
  // 地平线：天空下沿拟合成一条直线，够直才算
  let hz = null;
  if (pts.length > W * 0.55 && sky > 0.05 && sky < 0.85) {
    // 稳健拟合：先拟合一次，去掉离得远的点（树、楼、人挡住的那几列），再拟合
    const fit = (P) => { let sx = 0, sy = 0, sxx = 0, sxy = 0; for (const [x, y] of P) { sx += x; sy += y; sxx += x * x; sxy += x * y; } const k = P.length, b = (k * sxy - sx * sy) / Math.max(1e-6, k * sxx - sx * sx); return [(sy - b * sx) / k, b]; };
    let P = pts, [a, b] = fit(P);
    for (let it = 0; it < 3; it++) { const res = P.map(([x, y]) => Math.abs(y - a - b * x)).sort((u, v) => u - v), cut = Math.max(0.03, res[Math.floor(res.length * 0.6)] * 2); P = pts.filter(([x, y]) => Math.abs(y - a - b * x) < cut); if (P.length < 4) break; [a, b] = fit(P); }
    let e = 0; for (const [x, y] of P) e += (y - a - b * x) ** 2; e = Math.sqrt(e / Math.max(1, P.length));
    if (P.length > W * 0.5 && e < 0.03 && Math.abs(b) < 0.5) hz = { y: a + b * 0.5, slope: b, angle: Math.atan(b * H / W) * 180 / Math.PI };
  }
  // 竖直线条（建筑、门窗、柱子）：一列里很多行都是竖向边缘
  let vlines = 0, prev = false;
  for (let x = 1; x < W - 1; x++) {
    let c = 0; for (let y = 1; y < H - 1; y++) { const i = y * W + x; if (Math.abs(GX[i]) > 0.15 && Math.abs(GX[i]) > 2 * Math.abs(GY[i])) c++; }
    const on = c > (H - 2) * 0.35; if (on && !prev) vlines++; prev = on;
  }
  // 左右对称程度
  let sd = 0; for (let y = 0; y < H; y++) for (let x = 0; x < W / 2; x++) sd += Math.abs(L[y * W + x] - L[y * W + W - 1 - x]);
  const sym = Math.max(0, 1 - sd / (n / 2) / 0.12);
  // 视觉重心：和整体颜色差别越大、纹理越多的地方越"重"
  let wx = 0, wy = 0, ws = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const i = y * W + x, w = Math.hypot(R[i] - mr, G[i] - mg, B[i] - mb) + M[i] * 0.5; wx += w * (x + 0.5) / W; wy += w * (y + 0.5) / H; ws += w; }
  const bx = ws ? wx / ws : 0.5, by = ws ? wy / ws : 0.5;
  // 视觉焦点是否集中：重量分布越散（满屏都是东西）越不集中
  let vr = 0; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const i = y * W + x, w = Math.hypot(R[i] - mr, G[i] - mg, B[i] - mb) + M[i] * 0.5; vr += w * (((x + 0.5) / W - bx) ** 2 + ((y + 0.5) / H - by) ** 2); }
  const focus = Math.max(0, Math.min(1, (0.38 - Math.sqrt(ws ? vr / ws : 0.17)) / 0.14));
  const sorted = Array.from(L).sort((a, b) => a - b);
  return { W, H, L, mean, green, edge, sky, hz, vlines, sym, focus, bx, by, p5: sorted[Math.floor(n * 0.05)], p95: sorted[Math.floor(n * 0.95)] };
}
function userBox(c) { if (!c) return null; const o = userOri(), [cx, cy] = toUser(c.cx, c.cy); return { ...c, cx, cy, w: o ? c.h : c.w, h: o ? c.w : c.h }; }
function regionLum(f, b) {
  let s = 0, k = 0; const x0 = Math.max(0, Math.floor((b.cx - b.w / 2) * f.W)), x1 = Math.min(f.W - 1, Math.ceil((b.cx + b.w / 2) * f.W));
  const y0 = Math.max(0, Math.floor((b.cy - b.h / 2) * f.H)), y1 = Math.min(f.H - 1, Math.ceil((b.cy + b.h / 2) * f.H));
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) { s += f.L[y * f.W + x]; k++; }
  return k ? s / k : f.mean;
}
// 识别结果 + 画面特征 → 场景和画面元素
function classify(f) {
  const cs = candidates().map(userBox);
  const faces = cs.filter((c) => c.kind === 'face'), bigFace = faces.some((c) => c.w * c.h > 0.004);
  const persons = cs.filter((c) => c.label === 'person'), animals = cs.filter((c) => ANIMALS.has(c.label)), veh = cs.filter((c) => VEHICLES.has(c.label));
  const food = cs.filter((c) => FOOD.has(c.label) && c.label !== 'potted plant' && c.w * c.h > 0.02), plant = cs.some((c) => c.label === 'potted plant');
  const el = [];
  if (faces.length || persons.length) el.push('elPeople');
  if (f.sky > 0.08) el.push('elSky');
  if (f.green > 0.15 || plant) el.push('elPlant');
  if (f.vlines >= 2) el.push('elBuilding');
  if (veh.length || persons.length >= 3) el.push('elStreet');
  if (animals.length) el.push('elAnimal');
  if (food.length) el.push('elFood');
  if (f.mean < 0.16) el.push('elNight');
  let key;
  if (cs.some((c) => c.kind === 'group')) key = 'group';
  else if (bigFace || persons.some((p) => p.h > 0.45)) key = 'portrait';
  else if (animals.length) key = 'pet';
  else if (food.length) key = 'food';
  else if (veh.length && !persons.length) key = 'vehicle';
  else if (veh.length || persons.length >= 3) key = 'street';
  else if (persons.length) key = 'people';
  else if (f.mean < 0.16) key = 'night';
  else if (f.hz && f.sky > 0.1) key = 'landscape';
  else if (f.vlines >= 2 || (f.sym > 0.8 && f.vlines >= 1)) key = 'architecture';
  else if (f.green > 0.3 || plant) key = 'plants';
  else if (f.sky > 0.25) key = 'landscape';
  else key = 'general';
  return { key, el };
}

// ② 构图分析：按场景列出合适的摆放方式（tx/ty 是主体在成片里的位置，fill 是主体占画面的比例）
function variantsFor(sub, key, mode, f, step) {
  if (!sub) { if (!f.hz) return []; const a = [V('vHzLow', 0.5, 2 / 3, 0, 'h', 'hz'), V('vHzHigh', 0.5, 1 / 3, 0, 'h', 'hz')]; return f.sky > 0.4 ? a : a.reverse(); }
  return autoVariants(sub, f, step || 0, key);
}
// AI 构图：按主体类型在一组位置 × 大小里逐个试，打分后挑出风格不同的前三个（第一个是 AI 最推荐的，"换一个"看其他）
// 原则：只有合影、静物、很大的主体、对称的建筑才居中；其他主体放三分线/黄金分割点，朝空的一侧留白
// 物体：放大当前景放中下部，天际线放上三分；人像：眼睛在上三分，脸偏一侧，看的方向留空间
function autoVariants(sub, f, step, key) {
  const face = sub.kind === 'face', group = sub.kind === 'group', person = !face && !group && (sub.kind === 'person' || sub.label === 'person');
  const food = FOOD.has(sub.label) && sub.label !== 'potted plant', big = Math.max(sub.w, sub.h) > 0.5;
  const centerOK = group || food || big || (key === 'architecture' && f.sym > 0.6) || sub.h / Math.max(0.01, sub.w) > 2.2;
  let TX, TY, FILL, dim, pref;
  if (face) { TX = [1 / 3, 0.382, 0.5, 0.618, 2 / 3]; TY = [0.3, 0.34, 0.38]; FILL = [0.14, 0.2, 0.28, 0.36]; dim = 'h'; pref = 0.2; }
  else if (group) { TX = [0.5, 0.45, 0.55]; TY = [0.4, 0.45, 0.5]; FILL = [0.5, 0.6, 0.7]; dim = 'w'; pref = 0.62; }
  else if (person) { TX = [1 / 3, 0.382, 0.5, 0.618, 2 / 3]; TY = [0.5, 0.55, 0.6]; FILL = [0.4, 0.55, 0.7]; dim = 'h'; pref = 0.55; }
  else { TX = [1 / 3, 0.382, 0.5, 0.618, 2 / 3]; TY = [0.38, 0.5, 0.56, 0.618, 0.667]; FILL = [0.35, 0.45, 0.55, 0.65]; dim = sub.w > sub.h * 1.2 ? 'w' : 'max'; pref = 0.5; }
  const k = 1.25 ** step; pref = Math.min(0.92, pref * k); FILL = FILL.map((x) => Math.min(0.92, x * k));
  // 主体放哪一侧：主体本来偏哪边就放哪边（少挪手机）；在正中间时，放到背景"重"的另一侧，空的一侧留白
  const side = Math.abs(sub.cx - 0.5) > 0.06 ? (sub.cx < 0.5 ? -1 : 1) : (f.bx > 0.5 ? -1 : 1);
  const PTS = [[1 / 3, 1 / 3], [2 / 3, 1 / 3], [1 / 3, 2 / 3], [2 / 3, 2 / 3], [0.382, 0.382], [0.618, 0.382], [0.382, 0.618], [0.618, 0.618]];
  if (centerOK) PTS.push([0.5, 0.5], [0.5, 0.42], [0.5, 0.618]);
  if (face) PTS.push([1 / 3, 0.34], [2 / 3, 0.34], [0.382, 0.34], [0.618, 0.34]);
  const below = f.hz && sub.cy - sub.h / 2 > f.hz.y - 0.05; // 主体在地平线下面（站在地上的前景）
  const all = [];
  for (const tx of TX) for (const ty of TY) for (const fill of FILL) {
    const v = V('vAuto', tx, ty, fill, dim), fr = frameU(v, sub, f); if (!fr) continue;
    let r = scoreU(fr, sub, f, { fill: pref, dim }, PTS, true).total;
    if (below) { const hy = (f.hz.y - fr.cy) / fr.s + 0.5; r += 10 * Math.exp(-(((hy - 0.33) / 0.08) ** 2)); } // 天际线在上三分
    const sx = Math.sign(tx - 0.5);
    if (sx === 0) r -= centerOK ? 0 : 14; else r += sx === side ? 6 : 0; // 不该居中的不居中；顺着主体原来的一侧
    r -= fr.s > 1 ? 30 * (fr.s - 1) : 4 * Math.abs(Math.log(fr.s));
    r -= 12 * Math.max(0, Math.hypot(fr.cx - 0.5, fr.cy - 0.5) - 0.2);
    v.desc = tx < 0.45 ? (ty < 0.45 ? 'vLeftTop' : ty > 0.55 ? 'vLeftBottom' : 'vThirdL') : tx > 0.55 ? (ty < 0.45 ? 'vRightTop' : ty > 0.55 ? 'vRightBottom' : 'vThirdR') : 'vCenter';
    all.push({ v, r });
  }
  all.sort((a, b) => b.r - a.r);
  const out = [], used = new Set();
  for (const o of all) { if (used.has(o.v.desc)) continue; used.add(o.v.desc); out.push(o.v); if (out.length >= 3) break; }
  return out;
}
// 某个摆放方式对应的取景框（用户坐标，s 是框相对当前画面的大小）
function frameU(v, sub, f) {
  if (v.anchor === 'hz') { if (!f.hz) return null; return { cx: 0.5, cy: 0.5 + Math.max(-0.22, Math.min(0.22, f.hz.y - v.ty)), s: 1 }; }
  if (!sub) return null;
  const size = v.dim === 'w' ? sub.w : v.dim === 'max' ? Math.max(sub.w, sub.h) : sub.h;
  const s = v.fill ? Math.max(0.3, Math.min(1.6, size / v.fill)) : 1;
  return { cx: sub.cx - (v.tx - 0.5) * s, cy: sub.cy - (v.ty - 0.5) * s, s };
}

// ③ 审美评分：主体位置、大小、完整度、地平线、水平、平衡感，按场景加权，0–100
function scoreU(fr, sub, f, v, pts, noBal) {
  const P = [], map = (x, y) => [(x - fr.cx) / fr.s + 0.5, (y - fr.cy) / fr.s + 0.5];
  if (sub) {
    const [u, w] = map(sub.cx, sub.cy - (sub.kind === 'face' ? sub.h * 0.1 : 0)); // 人脸按眼睛位置算
    let d = 9; for (const p of pts) d = Math.min(d, Math.hypot(u - p[0], w - p[1]));
    P.push(['place', Math.exp(-((d / 0.08) ** 2)), 0.35]);
    if (v && v.fill) {
      const size = v.dim === 'w' ? sub.w : v.dim === 'max' ? Math.max(sub.w, sub.h) : sub.h;
      P.push(['size', Math.exp(-((Math.log(size / fr.s / v.fill) / 0.4) ** 2)), 0.2]);
    }
    const [u0, v0] = map(sub.cx - sub.w / 2, sub.cy - sub.h / 2), [u1, v1] = map(sub.cx + sub.w / 2, sub.cy + sub.h / 2), m = 0.02;
    const cut = Math.max(0, m - u0) + Math.max(0, u1 - 1 + m) + Math.max(0, m - v0) + Math.max(0, v1 - 1 + m);
    P.push(['edge', Math.max(0, 1 - (cut / Math.max(0.05, Math.min(u1 - u0, v1 - v0))) * 1.5), 0.15]);
  }
  if (f.hz) { const hy = map(0.5, f.hz.y)[1], d = Math.min(Math.abs(hy - 1 / 3), Math.abs(hy - 2 / 3)); P.push(['horizon', Math.exp(-((d / 0.06) ** 2)), sub ? 0.12 : 0.35]); }
  const ang = tilt != null ? tilt : f.hz ? f.hz.angle : null;
  if (ang != null) P.push(['level', Math.exp(-((ang / 2.5) ** 2)), f.hz || (scene && (scene.key === 'architecture' || scene.key === 'landscape')) ? 0.25 : 0.1]);
  if (!sub && scene && scene.key === 'architecture') P.push(['symmetry', f.sym, 0.25]); // 建筑：对称、竖线不歪
  else if (!sub && !f.hz) P.push(['focus', f.focus, 0.3]); // 没有明确主体：看画面有没有视觉焦点
  const bx = map(f.bx, f.by)[0]; if (!noBal) P.push(['balance', Math.max(0, 1 - Math.abs(bx - 0.5) * 2.5), 0.1]);
  let sw = 0, sv = 0; for (const [, val, w] of P) { sw += w; sv += val * w; }
  return { total: Math.round(35 + 65 * (sw ? sv / sw : 0.5)), parts: P };
}
// 候选方案按评分排序（原有顺序也有分量：第一个通常是这类主体最稳妥的构图）
function rankVariants(list, sub, f) {
  if (list.length <= 1) return list;
  return list.map((v, i) => { const fr = frameU(v, sub, f); return { v, r: fr ? scoreU(fr, sub, f, v, [[v.tx, v.ty]]).total - 5 * i - 12 * Math.abs(Math.log(fr.s)) : -1e9 }; })
    .filter((o) => o.r > -1e8).sort((a, b) => b.r - a.r).slice(0, 4).map((o) => o.v);
}

// ⑤ 参数和滤镜推荐：焦段、曝光、滤镜
const FILTER_FOR = {}; // 以后加新滤镜时在这里写"场景 → 滤镜序号"，没写的都用原片
function recommend() {
  if (!scene || !feat) return null;
  const k = scene.key, sub = userBox(subject), z0 = state.zoom, wide = minZoom() <= 0.55;
  let z = z0, ev = 0;
  if (k === 'portrait' && sub && sub.kind === 'face' && sub.h < 0.16 && z0 < 1.5) z = 2; // 人像用 2× 脸不变形、背景更干净
  else if ((k === 'plants' || k === 'food') && z0 < 1.5 && (!sub || sub.w * sub.h < 0.08)) z = 2;
  else if ((k === 'landscape' || k === 'architecture') && wide && z0 >= 0.95 && z0 < 1.5) z = 0.5; // 风景建筑用超广角装下更多
  else if (k === 'group' && z0 > 1.5) z = 1;
  if (sub && (k === 'portrait' || k === 'group')) { const fl = regionLum(feat, sub); if (fl < feat.mean - 0.12) ev = 0.7; else if (fl < feat.mean - 0.06) ev = 0.3; } // 逆光人脸提亮
  if (!ev && feat.p95 > 0.97 && (feat.sky > 0.25 || k === 'night')) ev = -0.3; // 亮天空、夜景灯光：压一点防过曝
  if (!ev && feat.mean < 0.28 && k !== 'night') ev = 0.3;
  const preset = FILTER_FOR[k] ?? 0;
  const zChange = Math.abs(z - z0) > 0.15, evChange = Math.abs(ev - state.ev) > 0.15, pChange = preset !== state.preset && !!PRESETS[preset];
  return { z, ev, preset, zChange, evChange, pChange, need: zChange || evChange || pChange };
}
function applyRec() {
  if (!aiRec) return;
  if (aiRec.zChange) animateZoom(aiRec.z);
  if (aiRec.evChange) { state.ev = aiRec.ev; newVideoFrame = true; showEv(); }
  if (aiRec.pChange) selectPreset(aiRec.preset);
  aiRec = { ...aiRec, need: false }; recCand = ''; toast(t('recApplied')); if (navigator.vibrate) navigator.vibrate(8);
}

function updatePlan(ts) {
  if (ts - lastScene > 300) {
    lastScene = ts;
    try {
      feat = analyzeScene(); const c = classify(feat);
      // 场景切换要连续 3 次（约 1 秒）一致，避免标签乱跳
      if (!scene) scene = c;
      else if (c.key === scene.key) { scene.el = c.el; sceneCandN = 0; }
      else if (!(plan && (aiPhase === 'frame' || aiPhase === 'done'))) { if (c.key === sceneCand) sceneCandN++; else { sceneCand = c.key; sceneCandN = 1; } if (sceneCandN >= 3) { scene = c; sceneCandN = 0; plan = null; fgoal = null; } } // 构图完成后场景先锁住，拉近后画面变了也不重来
      const r = recommend(), key = r ? JSON.stringify([r.z, r.ev, r.preset, r.need]) : '';
      if (key === recCand) { if (++recCandN >= 3) aiRec = r; } else { recCand = key; recCandN = 1; }
    } catch (e) {}
  }
  if (!feat || !scene) return;
  const sub = userBox(subject), haveAnchor = sub || feat.hz;
  if (!haveAnchor) {
    if (plan && ts - planLostAt > 2000) { plan = null; fsm = null; fgoal = null; resetFrame(true); setPhase('analyze', ts); }
    target = null;
  } else {
    planLostAt = ts;
    // 方案生成后保持住：同一个主体（位置连续）、同一个场景就不重做
    const same = plan && plan.mode === state.mode && plan.ori === userOri() && plan.scene === scene.key && (subject ? plan.at && near(plan.at, subject) < 0.3 : !plan.at);
    if (!same) {
      const vs = variantsFor(sub, scene.key, state.mode, feat, 0);
      if (vs.length) { plan = { label: subject ? subject.label : scene.key, kind: subject ? subject.kind : 'scene', scene: scene.key, mode: state.mode, variants: vs, ori: userOri(), idx: 0, step: 0, born: ts - 1000, at: subject ? { cx: subject.cx, cy: subject.cy } : null }; fgoal = null; if (aiPhase === 'done') setPhase('analyze', ts); }
      else plan = null;
    }
    if (plan) {
      if (subject) plan.at = { cx: subject.cx, cy: subject.cy };
      const v = plan.variants[Math.min(plan.idx, plan.variants.length - 1)], fu = frameU(v, sub, feat);
      if (fu) {
        const [cx, cy] = toScreen(fu.cx, fu.cy), f = { cx, cy, s: fu.s };
        // 目标框：小幅变化直接忽略（死区），大小变化更迟钝
        if (!fgoal) fgoal = f;
        else {
          if (Math.abs(f.cx - fgoal.cx) > 0.012) fgoal.cx += (f.cx - fgoal.cx) * 0.5;
          if (Math.abs(f.cy - fgoal.cy) > 0.012) fgoal.cy += (f.cy - fgoal.cy) * 0.5;
          if (Math.abs(f.s - fgoal.s) / fgoal.s > 0.06) fgoal.s += (f.s - fgoal.s) * 0.35;
        }
        if (!fsm) fsm = { ...fgoal };
        const [tx, ty] = toScreen(v.tx, v.ty);
        target = subject ? { x: tx, y: ty, rule: v.name, s: fgoal.s } : null;
        // 流程：分析（稳住手机）→ 对准圆环（偏太多时）→ 显示推荐框 → 自动拉近到推荐构图 → 完成
        const off = Math.hypot(fgoal.cx - 0.5, fgoal.cy - 0.5);
        if (aiPhase === 'analyze' && ts - phaseAt > 1600) setPhase(off > 0.2 && fgoal.s < 1.05 ? 'aim' : 'frame', ts);
        else if (aiPhase === 'aim' && off < 0.12) { setPhase('frame', ts); if (navigator.vibrate) navigator.vibrate(12); }
        else if (aiPhase === 'frame' && ts - phaseAt > 1000 && !capturing) {
          if (state.autoFrame && ts - manualZoomAt > 1500 && Math.abs(fsm.cx - fgoal.cx) < 0.05 && Math.abs(fsm.cy - fgoal.cy) < 0.05) { plan.framed = true; autoFrame(); setPhase('done', ts); }
          else if (!state.autoFrame) setPhase('done', ts);
        }
      }
    }
  }
  // 当前画面的实时评分（平滑一下，数字不乱跳）
  const pts = plan ? plan.variants.map((v) => [v.tx, v.ty]) : [[0.5, 0.5], ...THIRDS];
  const sc = scoreU({ cx: 0.5, cy: 0.5, s: 1 }, sub, feat, plan ? plan.variants[plan.idx] : null, pts);
  liveScore = liveScore == null ? sc.total : liveScore + (sc.total - liveScore) * 0.35; liveParts = sc.parts;
}
window.__evoAI = () => ({ feat: feat && { ...feat, L: undefined }, scene, liveScore, liveParts, plan: plan && { scene: plan.scene, idx: plan.idx, v: plan.variants.map((v) => v.name) }, subject, aiRec, cands: candidates().length }); // 调试用
let aiPhase = 'analyze', phaseAt = 0;
function setPhase(p, ts) { aiPhase = p; phaseAt = ts ?? performance.now(); }
// 继续拉近：同样的构图思路，主体再大一档
function closerFrame() {
  if (!plan || !feat || plan.step >= 3) return; const sub = userBox(subject); if (!sub) return;
  plan.step++; const vs = variantsFor(sub, plan.scene, state.mode, feat, plan.step); if (!vs.length) return;
  plan.variants = vs; plan.idx = 0; plan.framed = false; fgoal = null; setPhase('frame', performance.now() - 600); if (navigator.vibrate) navigator.vibrate(8);
}
function exitAi() { const b = document.querySelector('.modes button[data-mode="off"]'); if (b) b.click(); resetFrame(true); }
window.__evoAuto = (sub, f, step, key) => autoVariants(sub, f, step || 0, key || 'general').map((v) => [v.desc, +v.tx.toFixed(2), +v.ty.toFixed(2), v.fill]); // 调试用
function nextVariant() { if (!plan || plan.variants.length < 2) return; plan.idx = (plan.idx + 1) % plan.variants.length; plan.framed = false; fgoal = null; setPhase('frame', performance.now() - 400); if (navigator.vibrate) navigator.vibrate(8); }
function fitFrame() { if (plan) plan.framed = true; autoFrame(); }
// ---- AR 动效 ----
const PARTS = Array.from({ length: 140 }, () => ({ x: Math.random(), y: Math.random(), p: Math.random() * 6.28, r: 0.6 + Math.random() * 1.4 }));
function drawParticles(ts, W, H, dpr) {
  // 分析中：一片青色光点斜着流过画面，像在扫描
  octx.save(); octx.fillStyle = '#e8875e';
  for (const q of PARTS) {
    const k = (ts / 4000 + q.p) % 1, x = ((q.x + k * 0.35) % 1) * W, y = ((q.y + k * 0.5) % 1) * H;
    octx.globalAlpha = 0.25 + 0.6 * Math.abs(Math.sin(ts / 400 + q.p * 3)); octx.beginPath(); octx.arc(x, y, q.r * 1.6 * dpr, 0, 6.283); octx.fill();
  }
  octx.restore();
}
function drawRing(ts, W, H, dpr) {
  // 对准圆环：圆环在推荐构图的中心，屏幕中心是准星，把准星移进圆环
  const cx = fsm.cx * W, cy = fsm.cy * H, R = 20 * dpr * (1 + 0.06 * Math.sin(ts / 220));
  octx.save(); octx.shadowColor = '#e8875e'; octx.shadowBlur = 12 * dpr; octx.strokeStyle = '#e8875e'; octx.lineWidth = 2.5 * dpr;
  octx.beginPath(); octx.arc(cx, cy, R, 0, 6.283); octx.stroke();
  const sx = W / 2, sy = H / 2, a0 = 8 * dpr; octx.fillStyle = '#fff'; octx.shadowBlur = 6 * dpr;
  octx.beginPath(); octx.moveTo(sx, sy - a0); octx.lineTo(sx + a0 * 0.28, sy - a0 * 0.28); octx.lineTo(sx + a0, sy); octx.lineTo(sx + a0 * 0.28, sy + a0 * 0.28); octx.lineTo(sx, sy + a0); octx.lineTo(sx - a0 * 0.28, sy + a0 * 0.28); octx.lineTo(sx - a0, sy); octx.lineTo(sx - a0 * 0.28, sy - a0 * 0.28); octx.closePath(); octx.fill();
  octx.restore();
}
function drawGlowFrame(ts, W, H, dpr) {
  // 推荐构图框：发光圆角框 + 框内点阵，框外压暗
  const f = fsm, fx = (f.cx - f.s / 2) * W, fy = (f.cy - f.s / 2) * H, fw = f.s * W, fh = f.s * H, rr = 16 * dpr;
  octx.save(); octx.fillStyle = 'rgba(0,0,0,0.35)'; octx.beginPath(); octx.rect(0, 0, W, H); roundRect(fx, fy, fw, fh, rr, true); octx.fill('evenodd');
  octx.save(); roundRect(fx, fy, fw, fh, rr); octx.clip(); octx.fillStyle = '#fde6d8'; const sp = 13 * dpr, ph = (ts / 900) % 1;
  for (let y = fy + sp / 2; y < fy + fh; y += sp) for (let x = fx + sp / 2; x < fx + fw; x += sp) { octx.globalAlpha = 0.18 + 0.3 * Math.max(0, Math.sin((y - fy) / fh * 6.283 - ph * 6.283)); octx.fillRect(x - dpr, y - dpr, 2 * dpr, 2 * dpr); }
  octx.restore();
  octx.shadowColor = '#e8875e'; octx.shadowBlur = 16 * dpr; octx.strokeStyle = '#f3a888'; octx.lineWidth = 2.5 * dpr; roundRect(fx, fy, fw, fh, rr); octx.stroke();
  octx.restore();
}
function worstPart() { let worst = null, wv = 0.03; for (const [k, v, w] of liveParts || []) if ((1 - v) * w > wv) { wv = (1 - v) * w; worst = k; } return worst; }
function sceneText() { return scene ? t('sc_' + scene.key) + (scene.el.length ? ' · ' + scene.el.filter((e) => e !== { portrait: 'elPeople', people: 'elPeople', group: 'elPeople', street: 'elStreet', architecture: 'elBuilding', plants: 'elPlant', pet: 'elAnimal', food: 'elFood', night: 'elNight' }[scene.key]).slice(0, 3).map((e) => t(e)).join(' ') : '') : ''; }
function recText() {
  if (!aiRec) return ''; const p = [];
  if (aiRec.zChange) p.push(fmtZ(aiRec.z) + '×');
  p.push(t('p' + aiRec.preset));
  if (aiRec.evChange) p.push('☀ ' + (aiRec.ev > 0 ? '+' : aiRec.ev < 0 ? '−' : '±') + Math.abs(aiRec.ev).toFixed(1));
  return t('recPrefix') + ' ' + p.join(' · ');
}
let aiPanelOpen = false;
function renderAiPanel() {
  if (!aiPanelOpen || !liveParts) return;
  const rows = liveParts.map(([k, v]) => `<div class="prow"><span>${t('pt_' + k)}</span><i><b style="width:${Math.round(v * 100)}%"></b></i><em>${Math.round(v * 100)}</em></div>`).join('');
  let worst = null, wv = -1; for (const [k, v, w] of liveParts) if ((1 - v) * w > wv) { wv = (1 - v) * w; worst = k; }
  const html = `<div class="phead">${t('scoreTitle')} · ${Math.round(liveScore)} ${t('grade', liveScore)}</div><div class="psc">${sceneText()}</div>${rows}<div class="ptip">${worst && wv > 0.03 ? t('tip_' + worst) : t('goodShot')}</div><div class="pnote">${t('scoreNote')}</div>`;
  if (_dom.get('aiPanel') !== html) { _dom.set('aiPanel', html); $('aiPanel').innerHTML = html; }
  const pb = $('planbar'); $('aiPanel').style.top = (pb.offsetTop + pb.offsetHeight + 6) + 'px';
}

// 只在内容变化时才改 DOM，避免每帧触发页面重排
const _dom = new Map();
function setText(id, v) { const k = id + ':t'; if (_dom.get(k) === v) return; _dom.set(k, v); $(id).textContent = v; }
function setHidden(id, v) { const k = id + ':h'; if (_dom.get(k) === v) return; _dom.set(k, v); $(id).hidden = v; }
function setClass(id, c, v) { const k = id + ':' + c; if (_dom.get(k) === v) return; _dom.set(k, v); $(id).classList.toggle(c, v); }
function roundRect(x, y, w, h, r, keep) { if (!keep) octx.beginPath(); octx.moveTo(x + r, y); octx.arcTo(x + w, y, x + w, y + h, r); octx.arcTo(x + w, y + h, x, y + h, r); octx.arcTo(x, y + h, x, y, r); octx.arcTo(x, y, x + w, y, r); octx.closePath(); }
function drawOverlay(ts) {
  const W = ov.width, H = ov.height, dpr = W / box.w;
  octx.clearRect(0, 0, W, H);
  octx.lineWidth = 1 * dpr;
  if (state.grid) {
    octx.strokeStyle = 'rgba(255,255,255,0.3)'; octx.beginPath();
    for (const f of [1 / 3, 2 / 3]) { octx.moveTo(W * f, 0); octx.lineTo(W * f, H); octx.moveTo(0, H * f); octx.lineTo(W, H * f); }
    octx.stroke();
  }
  // 水平仪
  const lv = state.level && tilt != null; const levelOk = !lv || Math.abs(tilt) < 1.2;
  if (lv) {
    const L = Math.min(W, H) * 0.32, r = tilt * Math.PI / 180 * (state.flipLevel ? -1 : 1);
    octx.save(); octx.translate(W / 2, H / 2); octx.rotate(userOri() * Math.PI / 180); // 横拿时水平仪跟着转
    const cx = 0, cy = 0;
    octx.lineWidth = 2 * dpr; octx.strokeStyle = levelOk ? COL.ok : 'rgba(255,255,255,0.9)';
    octx.beginPath(); octx.moveTo(cx - L, cy); octx.lineTo(cx - L * 0.35, cy); octx.moveTo(cx + L * 0.35, cy); octx.lineTo(cx + L, cy); octx.stroke();
    if (!levelOk) {
      octx.strokeStyle = COL.accent; octx.beginPath();
      octx.moveTo(cx - Math.cos(r) * L * 0.3, cy - Math.sin(r) * L * 0.3); octx.lineTo(cx + Math.cos(r) * L * 0.3, cy + Math.sin(r) * L * 0.3); octx.stroke();
    }
    octx.restore();
  }
  let hint = '', ok = false;
  const aiOn = state.mode !== 'off' && state.cap !== 'video' && state.facing !== 'user';
  // AR：识别到的地平线。放在三分线上并且水平时变绿
  if (aiOn && feat && feat.hz) {
    const h = feat.hz, good = Math.min(Math.abs(h.y - 1 / 3), Math.abs(h.y - 2 / 3)) < 0.04 && Math.abs(h.angle) < 1.5;
    const [x0, y0] = toScreen(0.04, h.y - h.slope * 0.46), [x1, y1] = toScreen(0.96, h.y + h.slope * 0.46);
    octx.save(); octx.strokeStyle = good ? COL.ok : 'rgba(255,255,255,0.75)'; octx.lineWidth = 1.5 * dpr; if (!good) octx.setLineDash([10 * dpr, 6 * dpr]);
    octx.beginPath(); octx.moveTo(x0 * W, y0 * H); octx.lineTo(x1 * W, y1 * H); octx.stroke(); octx.restore();
  }
  if (!aiOn) hint = rec ? '' : lv ? (levelOk ? t('level') : t('tilted', Math.abs(tilt).toFixed(1))) : '';
  else if ((aiPhase === 'analyze' && (plan || ts - phaseAt < 2500)) || !scene) { drawParticles(ts, W, H, dpr); hint = t('analyzing'); }
  else if (plan && fsm && (aiPhase === 'aim' || aiPhase === 'frame')) {
    const dt = Math.min(0.1, (ts - lastDraw) / 1000), a = 1 - Math.exp(-dt / 0.35);
    if (fgoal) { fsm.cx += (fgoal.cx - fsm.cx) * a; fsm.cy += (fgoal.cy - fsm.cy) * a; fsm.s += (fgoal.s - fsm.s) * a; }
    if (aiPhase === 'aim') { drawRing(ts, W, H, dpr); hint = t('aimRing'); }
    else { drawGlowFrame(ts, W, H, dpr); hint = t('framing'); }
  }
  else if (!plan || !fsm) {
    // 没有可对齐的框：按评分给建议（风景、建筑等没有主体的场景也能用）
    if (lv && !levelOk) hint = t('straighten', Math.abs(tilt).toFixed(1));
    else if (feat && liveScore != null && liveScore >= 82) { hint = t('goodShot'); ok = levelOk; }
    else if (scene && !/portrait|group|pet|food|vehicle|people|street/.test(scene.key) && worstPart()) hint = t('tip_' + worstPart());
    else hint = aiOk ? t('noSubject') : t('searching');
  }
  else {
    // 屏幕上的框按时间平滑追向目标框（约 0.35 秒），看起来是滑过去而不是跳过去
    const dt = Math.min(0.1, (ts - lastDraw) / 1000), a = 1 - Math.exp(-dt / 0.35);
    if (fgoal) { fsm.cx += (fgoal.cx - fsm.cx) * a; fsm.cy += (fgoal.cy - fsm.cy) * a; fsm.s += (fgoal.s - fsm.s) * a; }
    const f = fsm, v = plan.variants[plan.idx];
    const fx = (f.cx - f.s / 2) * W, fy = (f.cy - f.s / 2) * H, fw = f.s * W, fh = f.s * H;
    const dx = f.cx - 0.5, dy = f.cy - 0.5, d = Math.hypot(dx, dy);
    // 进入"对齐"要求严一些，退出宽一些，避免在边界上来回闪
    const posOk = d < (okLatched ? 0.06 : 0.035), sizeOk = !v.fill || Math.abs(f.s - 1) < (okLatched ? 0.15 : 0.1);
    ok = posOk && sizeOk && levelOk; okLatched = ok;
    const col = ok ? COL.ok : '#ffffff';
    const scanning = ts - plan.born < 700;
    // 框外压暗，突出推荐取景
    octx.save(); octx.fillStyle = ok ? 'rgba(0,0,0,0.12)' : 'rgba(0,0,0,0.38)';
    octx.beginPath(); octx.rect(0, 0, W, H); roundRect(fx, fy, fw, fh, 10 * dpr, true); octx.fill('evenodd'); octx.restore();
    // 取景框
    octx.strokeStyle = col; octx.lineWidth = 1.5 * dpr; roundRect(fx, fy, fw, fh, 10 * dpr); octx.stroke();
    octx.lineWidth = 4 * dpr; octx.lineCap = 'round'; const c = Math.min(fw, fh) * 0.12;
    octx.beginPath();
    for (const [px, py, sx, sy] of [[fx, fy, 1, 1], [fx + fw, fy, -1, 1], [fx, fy + fh, 1, -1], [fx + fw, fy + fh, -1, -1]]) { octx.moveTo(px + sx * c, py); octx.lineTo(px, py); octx.lineTo(px, py + sy * c); }
    octx.stroke(); octx.lineCap = 'butt';
    // 扫描动画：新推荐出现时扫一遍
    if (scanning) {
      const p = (ts - plan.born) / 700, yy = fy + fh * p;
      const g = octx.createLinearGradient(0, yy - 40 * dpr, 0, yy); g.addColorStop(0, 'rgba(232,135,94,0)'); g.addColorStop(1, 'rgba(232,135,94,0.55)');
      octx.fillStyle = g; octx.fillRect(fx, yy - 40 * dpr, fw, 40 * dpr);
    }
    // 屏幕中心准星 + 框中心，没对齐时连一条虚线
    const sx = W / 2, sy = H / 2, cx = f.cx * W, cy = f.cy * H;
    octx.strokeStyle = 'rgba(255,255,255,0.9)'; octx.lineWidth = 1.5 * dpr;
    octx.beginPath(); octx.moveTo(sx - 9 * dpr, sy); octx.lineTo(sx + 9 * dpr, sy); octx.moveTo(sx, sy - 9 * dpr); octx.lineTo(sx, sy + 9 * dpr); octx.stroke();
    octx.fillStyle = col; octx.beginPath(); octx.arc(cx, cy, (posOk ? 9 : 6) * dpr, 0, Math.PI * 2); octx.fill();
    if (!posOk) { octx.setLineDash([4 * dpr, 5 * dpr]); octx.beginPath(); octx.moveTo(sx, sy); octx.lineTo(cx, cy); octx.stroke(); octx.setLineDash([]); }
    // AR 箭头：在画面边缘指出手机该往哪移，一闪一闪
    if (!posOk && !scanning) {
      const L0 = Math.hypot(dx, dy) || 1, ux = dx / L0, uy = dy / L0, R0 = Math.min(W, H) * 0.36, ax = sx + ux * R0, ay = sy + uy * R0, a0 = 13 * dpr;
      octx.save(); octx.globalAlpha = 0.55 + 0.45 * Math.abs(Math.sin(ts / 260)); octx.fillStyle = '#e8875e'; octx.translate(ax, ay); octx.rotate(Math.atan2(uy, ux));
      octx.beginPath(); octx.moveTo(a0, 0); octx.lineTo(-a0 * 0.7, -a0 * 0.8); octx.lineTo(-a0 * 0.3, 0); octx.lineTo(-a0 * 0.7, a0 * 0.8); octx.closePath(); octx.fill(); octx.restore();
    }
    if (scanning) hint = t('scanning');
    else if (ok) hint = t(aiPhase === 'done' ? 'aiDoneHint' : 'aligned');
    else if (!posOk) {
      // 框在右边 → 手机往右移，框就会回到中间
      const parts = [];
      const [ux, uy] = toUser(0.5 + dx, 0.5 + dy).map((v) => v - 0.5); // 按用户看到的方向说
      if (Math.abs(ux) > 0.025) parts.push(t(ux > 0 ? 'right' : 'left'));
      if (Math.abs(uy) > 0.025) parts.push(t(uy > 0 ? 'down' : 'up'));
      hint = t('alignMove', parts);
    } else if (!sizeOk) hint = f.s < 1 ? t('closer2') : t('backoff');
    else hint = t('straighten', Math.abs(tilt).toFixed(1));
    setText('altName', (subject ? labelName(plan.label) + ' · ' : '') + t(v.name) + (v.desc ? ' · ' + t(v.desc) : ''));
    setText('altCount', plan.variants.length > 1 ? `${plan.idx + 1}/${plan.variants.length}` : '');
  }
  // 顶部：场景 + 实时评分、换构图、参数推荐
  const showBar = aiOn && !!scene;
  setHidden('planbar', !showBar);
  if (showBar) {
    const sc = Math.round(liveScore ?? 0);
    setText('scoreNum', String(sc)); setClass('scoreNum', 'good', sc >= 80); setClass('scoreNum', 'low', sc < 60);
    setText('sceneName', sceneText());
    setHidden('btnRec', !(aiRec && aiRec.need)); if (aiRec && aiRec.need) setText('recText', recText());
  }
  setHidden('btnAlt', !(aiOn && plan && aiPhase === 'done' && plan.variants.length > 1)); setHidden('btnFit', true);
  setHidden('btnCloser', !(aiOn && plan && aiPhase === 'done' && subject && plan.step < 3)); setHidden('btnExit', !(aiOn && aiPhase === 'done'));
  setHidden('aiPanel', !(showBar && aiPanelOpen)); renderAiPanel();
  lastDraw = ts;
  // 提示文字至少稳定 0.5 秒才换，"构图到位"立即显示
  if (hint !== hintCand) { hintCand = hint; hintSince = ts; }
  if (hint !== hintShown && (ok || !hintShown || ts - hintSince > 500)) hintShown = hint;
  setText('hint', hintShown); setHidden('hint', !hintShown); setClass('hint', 'ok', ok && hintShown === hint);
  if (ok !== aligned) { aligned = ok; alignedSince = ts; if (ok && navigator.vibrate) navigator.vibrate(15); }
  setClass('shutter', 'ready', ok);
  // 自动拍
  const arc = $('ringArc');
  if (state.autoShoot && ok && ts - lastShot > 3000) {
    const p = Math.min(1, (ts - alignedSince) / 800);
    arc.style.strokeDashoffset = String(295.3 * (1 - p)); _dom.delete('arc');
    if (p >= 1) { lastShot = ts; fireShot(); }
  } else if (!_dom.get('arc')) { arc.style.strokeDashoffset = '295.3'; _dom.set('arc', 1); }
}

// ---------- 拍照与 AI 裁剪 ----------
let captureGL = null, lastShots = null, reviewIdx = 1;
const gallery = []; let galIdx = -1; // 本次拍摄的照片和视频（只在内存里，刷新后清空）
const nextVideoFrame = () => new Promise((r) => (hasRVFC ? video.requestVideoFrameCallback(() => r()) : setTimeout(r, 40)));
let capturing = false, hqHold = false; // hqHold：拍高清帧期间取景器定格，不显示 iPhone 换分辨率时颜色跳变的画面
async function grabHQ() {
  // 临时把相机切到最高分辨率，等新尺寸的画面到了再拍；失败就用当前画面
  const track = stream && stream.getVideoTracks()[0]; if (!track || !state.hq) return false;
  const w0 = video.videoWidth * video.videoHeight;
  try {
    await track.applyConstraints({ ...PHOTO_RES });
    const t0 = performance.now();
    while (video.videoWidth * video.videoHeight <= w0 && performance.now() - t0 < 1500) await nextVideoFrame();
    await nextVideoFrame(); await nextVideoFrame(); // 等自动曝光稳定一下
    return video.videoWidth * video.videoHeight > w0;
  } catch (e) { return false; }
}
async function restorePreview(changed) {
  if (!changed) return;
  const track = stream.getVideoTracks()[0];
  try { await track.applyConstraints({ ...PREVIEW_RES }); } catch (e) {}
  await nextVideoFrame(); await nextVideoFrame();
  // 如果相机没降回取景分辨率（会一直很卡），就重新打开相机
  if (video.videoWidth * video.videoHeight > 2000 * 1500) { try { await openCamera(); } catch (e) {} return; }
  if (hw) applyHwZoom(state.zoom);
  if (state.flash === 'torch') setTorch(true);
  layout();
}
// 快门声：用 Web Audio 合成一声短促的机械快门（静音键打开时 iPhone 不出声）
let actx = null;
function shutterSound() {
  if (!state.sound) return;
  try {
    actx = actx || new (window.AudioContext || window.webkitAudioContext)();
    const now = actx.currentTime, len = Math.floor(actx.sampleRate * 0.09);
    const buf = actx.createBuffer(1, len, actx.sampleRate), d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) { const t = i / actx.sampleRate; d[i] = (Math.random() * 2 - 1) * (Math.exp(-t * 90) + 0.5 * Math.exp(-Math.abs(t - 0.055) * 160)); }
    const src = actx.createBufferSource(); src.buffer = buf;
    const f = actx.createBiquadFilter(); f.type = 'bandpass'; f.frequency.value = 2400; f.Q.value = 0.8;
    const g = actx.createGain(); g.gain.value = 0.55;
    src.connect(f).connect(g).connect(actx.destination); src.start(now);
  } catch (e) {}
}
async function capture() {
  if (!video.videoWidth || capturing) return;
  capturing = true;
  shutterSound();
  const fl = $('flash'); fl.style.transition = 'none'; fl.style.opacity = '0.7';
  requestAnimationFrame(() => { fl.style.transition = 'opacity .25s'; fl.style.opacity = '0'; });
  const shotSub0 = subject ? { ...subject } : null, shotTarget0 = target ? { ...target } : null;
  let pre = null;
  try {
    if (!statGL) { const c = document.createElement('canvas'); c.width = 96; c.height = 72; statGL = makeGL(c, true); }
    statGL.draw(video, 96, 72, state.facing === 'user', cropUV(srcRect())); pre = statsOf(statGL.canvas);
  } catch (e) {}
  hqHold = true;
  const changed = await grabHQ();
  drawGain = null; drawLook = null; // 成片走和取景完全一样的渲染，再按量出来的差别对齐
  if (changed && hw) await applyHwZoom(state.zoom).catch(() => {});
  try { captureFrame(shotSub0, shotTarget0, changed ? pre : null); } finally { drawGain = null; drawLook = null; capturing = false; restorePreview(changed).finally(() => { hqHold = false; }); }
}
function captureFrame(shotSub0, shotTarget0, pre) {
  const r = srcRect(), vw = Math.round(r.sw), vh = Math.round(r.sh);
  const cv = document.createElement('canvas'); cv.width = vw; cv.height = vh;
  if (!captureGL || captureGL.canvas.width !== vw || captureGL.canvas.height !== vh) captureGL = makeGL(cv, true);
  captureGL.draw(video, vw, vh, state.facing === 'user', cropUV(r));
  const post = pre && statsOf(captureGL.canvas);
  if (post) { // 每个通道按明暗分位点映射，让成片的颜色、亮度、对比、暗部都和取景一样
    outMap = makeOutMap(pre, post); try { captureGL.draw(video, vw, vh, state.facing === 'user', cropUV(r)); } finally { outMap = null; }
  }
  const full = captureGL.canvas;
  const shotSub = shotSub0, shotTarget = shotTarget0;
  const shotTilt = state.level && tilt != null ? tilt * (state.flipLevel ? -1 : 1) : 0;
  const orig = document.createElement('canvas'); orig.width = vw; orig.height = vh; orig.getContext('2d').drawImage(full, 0, 0);
  let ai = null, note = '';
  if (state.crop) ({ canvas: ai, note } = aiCrop(orig, shotSub, shotTarget, shotTilt, shotTarget && shotTarget.s));
  const so = userOri();
  const o2 = finishPhoto(rotCanvas(orig, so)), a2 = ai ? finishPhoto(rotCanvas(ai, so)) : null;
  Promise.all([toBlob(o2), a2 ? toBlob(a2) : null]).then(([o, a]) => {
    for (const c of [orig, ai, o2, a2]) if (c) { c.width = 0; c.height = 0; } // 及时释放大画布，iOS 对画布内存很紧
    addToGallery({ type: 'photo', orig: o, ai: a, note });
    if (!state.autoShoot) openReview();
  });
}
// 日期水印、相纸白边
function finishPhoto(cv) {
  if (!state.dateStamp && !state.border) return cv;
  let out = cv;
  if (state.dateStamp) {
    const x = cv.getContext('2d'), W = cv.width, H = cv.height, fs = Math.round(Math.min(W, H) * 0.045);
    const d = new Date(), txt = `'${String(d.getFullYear()).slice(2)}  ${d.getMonth() + 1}  ${d.getDate()}`;
    x.save(); x.font = `600 ${fs}px "Courier New", ui-monospace, monospace`; x.textAlign = 'right'; x.textBaseline = 'bottom';
    x.shadowColor = 'rgba(255,110,40,0.9)'; x.shadowBlur = fs * 0.5; x.fillStyle = '#ffb347';
    x.fillText(txt, W - fs * 1.2, H - fs * 1.0); x.restore();
  }
  if (state.border) {
    const W = out.width, H = out.height, side = Math.round(Math.min(W, H) * 0.045), bottom = Math.round(Math.min(W, H) * 0.16);
    const b = document.createElement('canvas'); b.width = W + side * 2; b.height = H + side + bottom;
    const x = b.getContext('2d'); x.fillStyle = '#fbfaf6'; x.fillRect(0, 0, b.width, b.height); x.drawImage(out, side, side);
    x.fillStyle = '#9a958a'; x.font = `500 ${Math.round(bottom * 0.2)}px Georgia, serif`; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.fillText('Evo Camera', b.width / 2, H + side + bottom / 2);
    out = b;
  }
  return out;
}
const toBlob = (c) => new Promise((r) => c.toBlob(r, 'image/jpeg', 0.95));

function aiCrop(src, sub, tgt, tiltDeg, frameS) {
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
    k = Math.min(k0, frameS ? Math.max(0.4, frameS) : 0.82); // 按建议取景框的大小裁剪（二次构图）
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

function addToGallery(item) {
  gallery.push(item); galIdx = gallery.length - 1; lastShots = item;
  const th = $('thumb'); th.classList.remove('pop'); void th.offsetWidth; th.classList.add('pop'); // 缩略图弹一下
  if (item.type === 'photo') { $('thumb').style.backgroundImage = `url(${URL.createObjectURL(item.ai || item.orig)})`; $('thumb').textContent = ''; }
  else { $('thumb').style.backgroundImage = ''; $('thumb').textContent = '▶'; }
}
function openReview(idx) {
  if (!gallery.length) return;
  galIdx = typeof idx === 'number' ? idx : gallery.length - 1; lastShots = gallery[galIdx];
  reviewIdx = lastShots.ai ? 1 : 0;
  showReview(); $('review').hidden = false;
}
let reviewUrl = null;
function showReview() {
  const it = lastShots, isVid = it.type === 'video';
  if (reviewUrl) URL.revokeObjectURL(reviewUrl);
  const b = isVid ? it.blob : (reviewIdx === 1 ? it.ai : it.orig);
  reviewUrl = URL.createObjectURL(b);
  $('reviewImg').hidden = isVid; $('reviewVid').hidden = !isVid;
  if (isVid) { $('reviewVid').src = reviewUrl; } else { $('reviewVid').removeAttribute('src'); $('reviewImg').src = reviewUrl; }
  $('revTabs').hidden = isVid || !it.ai;
  $('tabAi').setAttribute('aria-pressed', String(reviewIdx === 1)); $('tabOrig').setAttribute('aria-pressed', String(reviewIdx === 0));
  $('revNote').textContent = isVid ? t('videoNote') : (reviewIdx === 1 ? (it.note || t('aiVersion')) : t('original')) + ' · ' + t('longPress');
  $('revSaveBoth').hidden = isVid || !it.ai; $('revEdit').hidden = isVid;
  $('revCount').textContent = `${galIdx + 1}/${gallery.length}`;
  $('revPrev').disabled = galIdx <= 0; $('revNext').disabled = galIdx >= gallery.length - 1;
  $('editFilters').hidden = !it.src; // 只有导入的照片可以在这里换滤镜
  if (it.src) [...$('editFilters').children].forEach((c, j) => { c.setAttribute('aria-pressed', String(j === it.preset)); const m = $('filters').children[j].firstChild; try { c.firstChild.getContext('2d').drawImage(m, 0, 0); } catch (e) {} });
}
async function save(blobs) {
  const stamp = new Date().toISOString().slice(0, 19).replace(/[-:T]/g, '');
  const files = blobs.map((b, i) => { const ext = b.type.includes('mp4') ? 'mp4' : b.type.includes('webm') ? 'webm' : 'jpg'; return new File([b], `evo_${stamp}_${i}.${ext}`, { type: b.type || 'image/jpeg' }); });
  try {
    if (navigator.canShare && navigator.canShare({ files })) { await navigator.share({ files }); return; }
  } catch (e) { if (e.name === 'AbortError') return; }
  $('revNote').textContent = t('cantSave');
}

// ---------- 拍后编辑：参数微调、旋转、裁剪比例、按住看修改前 ----------
const ED_TOOLS = ['exposure', 'contrast', 'saturation', 'temp', 'tint', 'highlights', 'shadows', 'fade', 'grain', 'vignette', 'sharpness', 'halation', 'film'];
const ED_RATIOS = [['orig', 0], ['1:1', 1], ['4:5', 4 / 5], ['3:4', 3 / 4], ['16:9', 16 / 9], ['9:16', 9 / 16]];
let ed = null;
const blobToCanvas = async (blob, maxSide) => {
  const img = new Image(); img.src = URL.createObjectURL(blob); await img.decode();
  const k = Math.min(1, maxSide / Math.max(img.naturalWidth, img.naturalHeight));
  const c = document.createElement('canvas'); c.width = Math.round(img.naturalWidth * k); c.height = Math.round(img.naturalHeight * k);
  c.getContext('2d').drawImage(img, 0, 0, c.width, c.height); URL.revokeObjectURL(img.src); return c;
};
function edGeom(src) {
  // 先旋转，再按比例居中裁剪
  const r = ed.rot % 180 !== 0, W = r ? src.height : src.width, H = r ? src.width : src.height;
  let cw = W, ch = H; const ar = ed.ratio;
  if (ar) { if (W / H > ar) cw = Math.round(H * ar); else ch = Math.round(W / ar); }
  const c = document.createElement('canvas'); c.width = cw; c.height = ch;
  const x = c.getContext('2d'); x.translate(cw / 2, ch / 2); x.rotate(ed.rot * Math.PI / 180); x.drawImage(src, -src.width / 2, -src.height / 2);
  return c;
}
const edParams = (p) => ({ ...Object.fromEntries(PARAMS.map((q) => [q.key, q.def])), ...p });
function edRender(before) {
  const g = edGeom(ed.prev), cv = $('editCv');
  if (cv.width !== g.width || cv.height !== g.height) { cv.width = g.width; cv.height = g.height; }
  ed.gl.draw(g, g.width, g.height, false, [0, 0, 1, 1], edParams(before ? {} : ed.p), 1);
}
function edSyncSlider() {
  const k = ed.tool, P = PARAMS.find((q) => q.key === k), sl = $('edSlider');
  sl.min = P.min; sl.max = P.max; sl.step = P.step; sl.value = ed.p[k] ?? P.def;
  $('edVal').textContent = (+sl.value).toFixed(2);
  [...$('edTools').children].forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.k === k)));
}
async function openEdit() {
  const it = lastShots; if (!it || it.type !== 'photo') return;
  const key = reviewIdx === 1 && it.ai ? 'ai' : 'orig';
  const prev = await blobToCanvas(it[key], 1280);
  ed = { it, key, prev, p: {}, rot: 0, ratio: 0, tool: 'exposure', gl: ed && ed.gl || makeGL($('editCv'), true) };
  $('reviewImg').hidden = true; $('editCv').hidden = false; $('editPanel').hidden = false;
  for (const id of ['revTabs', 'editFilters', 'actionsRow']) $(id).hidden = true;
  $('revNote').textContent = t('edHold');
  [...$('edRatios').children].forEach((x, i) => x.setAttribute('aria-pressed', String(i === 0)));
  edTab('adj'); edSyncSlider(); edRender();
}
function closeEdit() {
  ed && (ed.prev.width = 0);
  $('editCv').hidden = true; $('editPanel').hidden = true; $('actionsRow').hidden = false; ed = ed ? { gl: ed.gl } : null;
  showReview();
}
function edTab(tab) {
  $('edAdjBox').hidden = tab !== 'adj'; $('edCropBox').hidden = tab !== 'crop';
  [...$('edTabs').children].forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.tab === tab)));
}
async function finishEdit() {
  $('revNote').textContent = t('edSaving'); await new Promise((r) => setTimeout(r, 30));
  const full = await blobToCanvas(ed.it[ed.key], 4096), g = edGeom(full); full.width = 0;
  const out = document.createElement('canvas'); out.width = g.width; out.height = g.height;
  makeGL(out, true).draw(g, g.width, g.height, false, [0, 0, 1, 1], edParams(ed.p), 1);
  const c2 = document.createElement('canvas'); c2.width = out.width; c2.height = out.height; c2.getContext('2d').drawImage(out, 0, 0);
  const blob = await toBlob(c2); g.width = 0; c2.width = 0; out.width = 0;
  ed.it[ed.key] = blob;
  if (ed.key === 'orig') addThumbFor(ed.it);
  closeEdit();
}
function addThumbFor(it) { if (it === gallery[gallery.length - 1]) $('thumb').style.backgroundImage = `url(${URL.createObjectURL(it.ai || it.orig)})`; }
function buildEditUI() {
  for (const k of ED_TOOLS) { const b = document.createElement('button'); b.dataset.k = k; b.setAttribute('data-i18n', k); b.textContent = t(k); b.onclick = () => { ed.tool = k; edSyncSlider(); }; $('edTools').append(b); }
  $('edSlider').oninput = (e) => { ed.p[ed.tool] = +e.target.value; $('edVal').textContent = (+e.target.value).toFixed(2); if (!edRender.q) { edRender.q = 1; requestAnimationFrame(() => { edRender.q = 0; edRender(); }); } };
  $('edSlider').ondblclick = () => { delete ed.p[ed.tool]; edSyncSlider(); edRender(); };
  for (const [name, ar] of ED_RATIOS) { const b = document.createElement('button'); b.textContent = name === 'orig' ? t('edOrig') : name; if (name === 'orig') b.setAttribute('data-i18n', 'edOrig'); b.onclick = () => { ed.ratio = ar; [...$('edRatios').children].forEach((x) => x.setAttribute('aria-pressed', String(x === b))); edRender(); }; $('edRatios').append(b); }
  $('edRotate').onclick = () => { ed.rot = (ed.rot + 90) % 360; edRender(); };
  [...$('edTabs').children].forEach((b) => (b.onclick = () => edTab(b.dataset.tab)));
  $('edCancel').onclick = closeEdit; $('edDone').onclick = finishEdit;
  $('edReset').onclick = () => { ed.p = {}; ed.rot = 0; ed.ratio = 0; edSyncSlider(); edRender(); };
  $('revEdit').onclick = openEdit;
  const cv = $('editCv');
  cv.addEventListener('pointerdown', () => ed && ed.prev && ed.prev.width && edRender(true));
  for (const ev of ['pointerup', 'pointercancel', 'pointerleave']) cv.addEventListener(ev, () => ed && ed.prev && ed.prev.width && edRender());
}

// ---------- 录像（带滤镜） ----------
let rec = null;
async function toggleRecord() {
  if (rec) { rec.mr.stop(); return; }
  if (!window.MediaRecorder || !HTMLCanvasElement.prototype.captureStream) { toast(t('noRecord')); return; }
  let audio = null;
  try { audio = await navigator.mediaDevices.getUserMedia({ audio: true }); } catch (e) { /* 没有麦克风权限就录无声视频 */ }
  // iOS 上单独再要一次麦克风，有时会把正在用的摄像头停掉：发现摄像头断了就重新打开
  const vt = stream && stream.getVideoTracks()[0];
  if (!vt || vt.readyState === 'ended' || vt.muted) { try { await openCamera(); await nextVideoFrame(); } catch (e) {} }
  const r = srcRect(), k = 1; // 录像按相机原始分辨率录（取景 1920×1440），不再缩到 1080
  const cv = document.createElement('canvas'); cv.width = Math.round(r.sw * k / 2) * 2; cv.height = Math.round(r.sh * k / 2) * 2;
  const gl = makeGL(cv, true); gl.draw(video, cv.width, cv.height, state.facing === 'user', cropUV(r));
  const vs = cv.captureStream(30); if (audio) audio.getAudioTracks().forEach((tr) => vs.addTrack(tr));
  const mime = ['video/mp4;codecs=avc1', 'video/mp4', 'video/webm;codecs=vp9', 'video/webm'].find((m) => MediaRecorder.isTypeSupported(m)) || '';
  const mr = new MediaRecorder(vs, mime ? { mimeType: mime, videoBitsPerSecond: 24e6 } : undefined); const chunks = [];
  mr.ondataavailable = (e) => { if (e.data.size) chunks.push(e.data); };
  mr.onstop = () => {
    clearInterval(rec.iv); if (audio) audio.getTracks().forEach((tr) => tr.stop());
    rec = null; $('shutter').classList.remove('rec'); $('recTime').hidden = true;
    const blob = new Blob(chunks, { type: (mr.mimeType || mime || 'video/mp4').split(';')[0] });
    addToGallery({ type: 'video', blob }); openReview();
  };
  mr.start(1000);
  const t0 = performance.now();
  rec = { mr, gl, cv, iv: setInterval(() => { const s = Math.floor((performance.now() - t0) / 1000); $('recTime').textContent = `● ${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`; }, 500) };
  $('recTime').textContent = '● 00:00'; $('recTime').hidden = false; $('shutter').classList.add('rec');
}

// ---------- 相册导入后期 ----------
let importGL = null;
function stillDetect(cv) {
  // 用后台线程识别一张静态照片
  return new Promise(async (resolve) => {
    if (!worker || !workerReady) return resolve([]);
    const k = 512 / Math.max(cv.width, cv.height), s = document.createElement('canvas');
    s.width = Math.round(cv.width * k); s.height = Math.round(cv.height * k); s.getContext('2d').drawImage(cv, 0, 0, s.width, s.height);
    const bitmap = await createImageBitmap(s), id = ++frameId;
    stillWaiters.set(id, resolve); worker.postMessage({ type: 'frame', id, bitmap, hasFace: false }, [bitmap]);
    setTimeout(() => { if (stillWaiters.has(id)) { stillWaiters.delete(id); resolve([]); } }, 6000);
  });
}
async function importPhoto(file) {
  toast(t('importing'));
  const img = new Image(); img.src = URL.createObjectURL(file);
  try { await img.decode(); } catch (e) { toast(t('importFail')); return; }
  const k = Math.min(1, 4096 / Math.max(img.naturalWidth, img.naturalHeight));
  const src = document.createElement('canvas'); src.width = Math.round(img.naturalWidth * k); src.height = Math.round(img.naturalHeight * k);
  src.getContext('2d').drawImage(img, 0, 0, src.width, src.height); URL.revokeObjectURL(img.src);
  const found = await stillDetect(src);
  // 选主体：合影 > 人脸 > 其他，按 AI 自动规则构图
  let sub = null, bw = 0;
  for (const d of found) { const c = mk(d, { label: d.label, kind: d.kind, score: d.score }); const w = weight(c); if (w > bw) { bw = w; sub = c; } }
  const item = { type: 'photo', src, sub, tgt: sub ? chooseTarget(sub, state.mode === 'off' ? 'auto' : state.mode) : null, preset: state.preset };
  await reprocessImport(item, state.preset, true);
  addToGallery(item); openReview();
}
async function reprocessImport(item, presetIdx, first) {
  const src = item.src, W = src.width, H = src.height;
  if (!first) $('revNote').textContent = t('importing');
  await new Promise((r) => setTimeout(r, 30));
  if (!importGL || importGL.canvas.width !== W || importGL.canvas.height !== H) { const c = document.createElement('canvas'); c.width = W; c.height = H; importGL = makeGL(c, true); }
  const cv = importGL.canvas;
  importGL.draw(src, W, H, false, [0, 0, 1, 1], presetIdx === state.preset ? state.params : presetParams(presetIdx), state.strength);
  const orig = document.createElement('canvas'); orig.width = W; orig.height = H; orig.getContext('2d').drawImage(cv, 0, 0);
  const crop = item.sub ? aiCrop(orig, item.sub, item.tgt, 0) : { canvas: null, note: '' };
  const [o, a] = await Promise.all([toBlob(finishPhoto(orig)), crop.canvas ? toBlob(finishPhoto(crop.canvas)) : null]);
  Object.assign(item, { orig: o, ai: a, note: crop.note, preset: presetIdx });
  if (!first) { reviewIdx = a ? reviewIdx : 0; showReview(); }
}

// ---------- 界面 ----------
function buildUI() {
  const fwrap = $('filters');
  PRESETS.forEach((pr, i) => {
    const b = document.createElement('button'); b.setAttribute('aria-pressed', String(i === 0));
    const sw = document.createElement('canvas'); sw.className = 'sw'; sw.width = 100; sw.height = 100;
    const nm = document.createElement('span'); nm.textContent = t('p' + i);
    b.append(sw, nm);
    b.onclick = () => selectPreset(i);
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
  $('s_strength').oninput = (e) => { state.strength = +e.target.value; $('o_strength').textContent = Math.round(state.strength * 100) + '%'; };
  $('optDate').onchange = (e) => { state.dateStamp = e.target.checked; };
  $('optHQ').onchange = (e) => { state.hq = e.target.checked; };
  $('optBorder').onchange = (e) => { state.border = e.target.checked; };
  document.querySelectorAll('.modes button').forEach((b) => b.onclick = () => {
    state.mode = b.dataset.mode; syncTools(); plan = null; fsm = null; fgoal = null; if (lock && lock.auto) lock = null; document.querySelectorAll('.modes button').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
  });
  $('shutter').onclick = () => (state.cap === 'video' ? toggleRecord() : shoot());
  $('btnFlash').onclick = () => {
    state.flash = FLASH_MODES[(FLASH_MODES.indexOf(state.flash) + 1) % FLASH_MODES.length];
    if (state.facing === 'user' && state.flash === 'torch') state.flash = 'off'; // 前摄没有常亮
    if (state.facing === 'environment' && state.flash !== 'off' && !torchOK) { state.flash = 'off'; syncTopBar(); toast(t('noTorch')); return; }
    setTorch(state.flash === 'torch'); syncTopBar(); toast(t('flash_' + state.flash));
  };
  $('btnTimer').onclick = () => { state.timer = state.timer === 0 ? 3 : state.timer === 3 ? 10 : 0; syncTopBar(); toast(state.timer ? t('timerOn', state.timer) : t('timerOff')); };
  $('btnAlt').onclick = (e) => { e.stopPropagation(); nextVariant(); };
  $('btnFit').onclick = (e) => { e.stopPropagation(); fitFrame(); };
  $('btnRec').onclick = (e) => { e.stopPropagation(); applyRec(); };
  $('btnCloser').onclick = (e) => { e.stopPropagation(); closerFrame(); };
  $('btnExit').onclick = (e) => { e.stopPropagation(); exitAi(); };
  $('btnScene').onclick = (e) => { e.stopPropagation(); aiPanelOpen = !aiPanelOpen; _dom.delete('aiPanel'); };
  $('aiPanel').onclick = (e) => { e.stopPropagation(); aiPanelOpen = false; };
  $('lenses').addEventListener('pointerdown', onLensDown);
  $('lenses').addEventListener('pointermove', onLensMove);
  $('lenses').addEventListener('pointerup', onLensUp);
  $('lenses').addEventListener('pointercancel', onLensUp);
  $('lenses').addEventListener('click', (e) => e.stopPropagation());
  $('btnRatio').onclick = () => {
    if (rec) return;
    const keys = Object.keys(RATIOS); state.ratio = keys[(keys.indexOf(state.ratio) + 1) % keys.length];
    subject = null; if (lock) lock = null; layout(); syncTopBar();
  };
  stage.addEventListener('touchstart', onTouchStart, { passive: true });
  stage.addEventListener('touchmove', onTouchMove, { passive: false });
  stage.addEventListener('touchend', onTouchEnd, { passive: true });
  stage.addEventListener('click', onTap);
  $('thumb').onclick = () => openReview();
  $('btnAuto').onclick = () => { state.autoShoot = !state.autoShoot; $('btnAuto').setAttribute('aria-pressed', String(state.autoShoot)); $('autolab').textContent = state.autoShoot ? t('autoOn') : ''; };
  $('btnAdjust').onclick = () => { $('adjust').hidden = false; $('camInfo').textContent = camInfo && `${video.videoWidth}×${video.videoHeight} · ${camInfo}`; };
  $('adjDone').onclick = () => { $('adjust').hidden = true; };
  $('btnFlip').onclick = async () => { state.facing = state.facing === 'user' ? 'environment' : 'user'; document.body.classList.toggle('frontcam', state.facing === 'user'); state.lens = 'wide'; state.zoom = 1; state.dzoom = 1; hw = null; af = { z: 1, px: 0, py: 0 }; afGoal = null; afBase = null; plan = null; fsm = null; fgoal = null; if (state.flash === 'torch') state.flash = 'off'; syncTopBar(); subject = null; lock = null; aiFaces = []; aiObjs = []; try { await openCamera(); } catch (e) { $('hint').textContent = t('flipFail') + e.message; } };
  for (const [id, key] of [['optGrid', 'grid'], ['optLevel', 'level'], ['optCrop', 'crop'], ['optFlipLevel', 'flipLevel'], ['optAutoFrame', 'autoFrame'], ['optSound', 'sound'], ['optStab', 'stab']]) $(id).onchange = (e) => { state[key] = e.target.checked; };
  $('evBadge').onclick = () => { state.ev = 0; newVideoFrame = true; showEv(); };
  $('optHisto').onchange = (e) => { state.histo = e.target.checked; $('histo').hidden = !state.histo; };
  $('revClose').onclick = () => { if (ed && ed.prev) closeEdit(); $('review').hidden = true; lastVF = performance.now(); if (video.paused) resumeCamera(false); };
  $('tabAi').onclick = () => { reviewIdx = 1; showReview(); };
  $('tabOrig').onclick = () => { reviewIdx = 0; showReview(); };
  $('revSave').onclick = () => save([lastShots.type === 'video' ? lastShots.blob : reviewIdx === 1 ? lastShots.ai : lastShots.orig]);
  $('revPrev').onclick = () => openReview(Math.max(0, galIdx - 1));
  $('revNext').onclick = () => openReview(Math.min(gallery.length - 1, galIdx + 1));
  $('btnImport').onclick = () => $('fileImport').click();
  document.querySelectorAll('.tool[data-tool]').forEach((b) => (b.onclick = () => (b.dataset.tool === 'mode' ? cycleMode() : openTool(b.dataset.tool))));
  $('btnFilter').onclick = () => { openTool('filter'); updateSwatches(); };
  $('evSlider').oninput = (e) => { state.ev = +e.target.value; newVideoFrame = true; showEv(); };
  $('wbSlider').oninput = (e) => { state.wb = +e.target.value; newVideoFrame = true; syncTools(); };
  $('evSlider').ondblclick = () => { state.ev = 0; newVideoFrame = true; showEv(); };
  $('wbSlider').ondblclick = () => { state.wb = 0; newVideoFrame = true; syncTools(); };
  $('fileImport').onchange = (e) => { const f = e.target.files[0]; e.target.value = ''; if (f) importPhoto(f); };
  document.querySelectorAll('#capSeg button').forEach((b) => b.onclick = () => {
    if (rec) return; state.cap = b.dataset.cap;
    $('shutter').classList.toggle('vid', state.cap === 'video');
    document.body.classList.toggle('vidmode', state.cap === 'video'); // 录像不要 AI 构图：隐藏构图和自动拍按钮
    if (state.cap === 'video' && !$('toolPanel').hidden) openTool(''); // 旧版的 .modesrow 已删掉，之前这里报错导致切不到录像
    document.querySelectorAll('#capSeg button').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
    centerCap(); if (navigator.vibrate) navigator.vibrate(6);
  });
  // 左右滑动切换拍照/录像
  let capX = null;
  $('capSeg').addEventListener('touchstart', (e) => { capX = e.touches[0].clientX; }, { passive: true });
  $('capSeg').addEventListener('touchend', (e) => {
    if (capX == null) return; const dx = e.changedTouches[0].clientX - capX; capX = null; if (Math.abs(dx) < 24) return;
    const bs = [...document.querySelectorAll('#capSeg button')], i = bs.findIndex((x) => x.getAttribute('aria-pressed') === 'true'), j = Math.max(0, Math.min(bs.length - 1, i + (dx < 0 ? 1 : -1)));
    if (j !== i) bs[j].click();
  });
  addEventListener('resize', centerCap); setTimeout(centerCap, 0); if (document.fonts) document.fonts.ready.then(centerCap);
  PRESETS.forEach((pr, i) => {
    const b = document.createElement('button'); const nm = document.createElement('span'); nm.textContent = t('p' + i);
    const sw = document.createElement('canvas'); sw.className = 'sw'; sw.width = 100; sw.height = 100; b.append(sw, nm);
    b.onclick = () => { if (lastShots && lastShots.src) reprocessImport(lastShots, i); };
    $('editFilters').append(b);
  });
  $('revSaveBoth').onclick = () => save([lastShots.orig, lastShots.ai]);
  buildEditUI();
}
function presetParams(i) { return { ...Object.fromEntries(PARAMS.map((x) => [x.key, x.def])), split: NO_SPLIT, lut: PRESETS[i].lut || null, ...PRESETS[i].p }; }
function selectPreset(i) {
  state.preset = i; state.params = presetParams(i);
  if (PRESETS[i].date !== undefined) { state.dateStamp = PRESETS[i].date; $('optDate').checked = state.dateStamp; }
  [...$('filters').children].forEach((c, j) => c.setAttribute('aria-pressed', String(j === i)));
  syncSliders(); toast(t('p' + i)); syncFilterDot();
}
// 滤镜缩略图：用当前取景画面实时预览每一款滤镜的效果
let swatchGL = null;
// 先把画面缩成 100×100 小图，再每帧只渲染一款滤镜，避免一次性 17 次全尺寸上传造成卡顿
const swSrc = document.createElement('canvas'); swSrc.width = 100; swSrc.height = 100;
let swQueue = 0;
// 滤镜缩略图改为静态：用一张内置的小样图（天空、太阳、山、草地）套每款滤镜渲染一次，不再实时读取取景画面（之前会拖慢取景）
let swDone = false;
function drawSample(c) {
  const g = c.getContext('2d'), sky = g.createLinearGradient(0, 0, 0, 62);
  sky.addColorStop(0, '#7fb2e5'); sky.addColorStop(1, '#f2d7b0'); g.fillStyle = sky; g.fillRect(0, 0, 100, 100);
  g.fillStyle = '#ffe9b8'; g.beginPath(); g.arc(70, 40, 11, 0, 6.283); g.fill();
  g.fillStyle = '#6f8f6a'; g.beginPath(); g.moveTo(0, 66); g.quadraticCurveTo(30, 44, 58, 62); g.quadraticCurveTo(80, 52, 100, 60); g.lineTo(100, 100); g.lineTo(0, 100); g.fill();
  g.fillStyle = '#c96442'; g.fillRect(22, 70, 12, 16); g.fillStyle = '#3f5a3c'; g.fillRect(0, 84, 100, 16);
}
function updateSwatches() {
  if (swDone || swQueue) return;
  try {
    if (!swatchGL) { const c = document.createElement('canvas'); c.width = 100; c.height = 100; swatchGL = makeGL(c, true); }
    drawSample(swSrc);
    const btns = [...$('filters').children]; let i = 0; swQueue = 1;
    const step = () => {
      if (i >= btns.length) { swQueue = 0; swDone = true; syncFilterDot(); return; }
      swatchGL.draw(swSrc, 100, 100, false, [0, 0, 1, 1], presetParams(i), 1, false);
      btns[i].firstChild.getContext('2d').drawImage(swatchGL.canvas, 0, 0); i++;
      requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  } catch (e) { swQueue = 0; /* 缩略图失败不影响拍照 */ }
}
// 让选中的模式停在转盘正中
function centerCap() {
  const seg = $('capSeg'), tr = $('capTrack'), b = seg.querySelector('button[aria-pressed="true"]'); if (!b) return;
  tr.style.transform = `translateX(${seg.clientWidth / 2 - (b.offsetLeft + b.offsetWidth / 2)}px)`;
}
function syncSliders() {
  for (const p of PARAMS) { const v = state.params[p.key]; $('s_' + p.key).value = v; $('o_' + p.key).textContent = v.toFixed(2); }
}

buildUI();
applyLang();
document.querySelectorAll('[data-seg]').forEach((seg) => seg.querySelectorAll('button').forEach((b) => b.onclick = () => setPref(seg.dataset.seg, b.dataset.v)));
matchMedia('(prefers-color-scheme: dark)').addEventListener?.('change', syncSegs);
// 开场动画后直接进入相机（相机在动画期间就开始打开）；打不开时才显示开始页和按钮
let camStarted = false;
async function startCamera(fromTap) {
  if (camStarted) return; const err = $('startErr'); err.hidden = true;
  if (fromTap) enableMotion(); // 水平仪的权限必须在点击里请求，iOS 才会弹；自动进入时改为第一次触摸屏幕时请求
  try {
    if (!navigator.mediaDevices?.getUserMedia) throw new Error(t('needHttps'));
    await openCamera();
    await findLenses();
    if (lenses.triple || lenses.dualWide) { try { await openCamera(); } catch (e) {} } // 换成多镜头虚拟相机，变焦才平滑
    renderLenses();
    view = makeGL(viewCv, false);
    setTimeout(updateSwatches, 300);
    $('start').hidden = true; camStarted = true;
    requestAnimationFrame(frame);
    loadModels();
  } catch (e) {
    err.textContent = (e.name === 'NotAllowedError' ? t('noPerm') : t('openFail') + e.message);
    err.hidden = false; $('start').classList.remove('auto');
  }
}
$('btnStart').onclick = () => startCamera(true);
document.addEventListener('touchend', () => enableMotion(), { once: true });
startCamera(false);
