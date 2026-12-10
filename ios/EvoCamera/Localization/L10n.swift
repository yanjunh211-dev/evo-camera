import Foundation

/// 中英文文字。App 里可以随时切换语言（默认英文），所以不用系统的 .strings 文件，直接查表。
/// 用法：tr("photo")、tr.format("timerOn", 3)
struct Tr {
    let lang: AppLanguage
    init(_ lang: AppLanguage) { self.lang = lang }

    func callAsFunction(_ key: String) -> String {
        (lang == .zh ? Tr.zh[key] : Tr.en[key]) ?? Tr.en[key] ?? key
    }

    func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: self(key), arguments: args)
    }

    static let en: [String: String] = [
        // 拍摄
        "photo": "Photo", "video": "Video", "shoot": "Take photo", "flip": "Switch camera", "lastPhoto": "Last photo",
        "filtersLabel": "Filters", "adjust": "Adjust", "settings": "Settings", "done": "Done", "back": "Back", "on": "On",
        "flash": "Flash", "flash_off": "Flash off", "flash_auto": "Flash auto", "flash_on": "Flash on",
        "timerOn": "Timer %ds", "timerOff": "Timer off",
        "autoShoot": "Shoot when framed", "autoOn": "Auto shoot on", "autoOff": "Auto shoot off",
        "modeAuto": "AI framing on", "modeOffToast": "AI framing off",
        "tlMode": "Framing", "tlEv": "EV", "tlWb": "WB", "wbAuto": "Auto", "videoFormat": "Video format", "live": "Live Photo", "liveOn": "Live Photo on", "liveOff": "Live Photo off", "liveFail": "Saved as a still photo, Live Photo failed", "tlRatio": "Ratio", "tlTimer": "Timer", "tlImport": "Import",
        "importing": "Processing photo…", "importFail": "Couldn’t open this photo", "noRecord": "Couldn’t start recording",
        "saveFail": "Couldn’t take the photo", "noPhotoPerm": "Allow Photos access in Settings to save", "savedToPhotos": "Saved to your Photos",
        // 调色
        "strength": "Filter strength", "exposure": "Exposure", "contrast": "Contrast", "saturation": "Saturation",
        "temp": "Warmth", "tint": "Tint", "highlights": "Highlights", "shadows": "Shadows", "sharpness": "Sharpness",
        "fade": "Fade", "grain": "Grain", "vignette": "Vignette", "edReset": "Reset",
        "p0": "Natural", "p1": "Los Angeles", "p2": "Vintage Film", "p3": "Cyberpunk", "p4": "Manhattan", "p5": "Dark", "p6": "Light & Shadow", "p7": "Clear Sky",
        "stTone": "Tone", "stColor": "Color", "stIntensity": "Intensity",
        "stLight": "Light", "stDark": "Dark", "stMuted": "Soft", "stRich": "Rich",
        // 设置
        "sectCompose": "Framing", "optGrid": "Thirds grid", "optLevel": "Level",
        "optAutoFrame": "AI auto framing", "optAutoFrameSub": "Zooms in and moves to the best composition once a subject is found",
        "sectCamera": "Camera", "optMaxRes": "Max resolution",
        "optMaxResSub": "Photos use one lens at a time, each at its highest resolution. Switching lenses pauses for about 0.3 s and the viewfinder may drop to 30 fps. Live Photos are off while this is on",
        "lastPhotoRes": "Last photo:", "sectApp": "Appearance", "theme": "Theme", "light": "Light", "dark": "Dark", "language": "Language",
        // AI 构图
        "searching": "Looking for a subject…", "noSubject": "No subject found. Tap the screen to pick one",
        "analyzing": "AI is reading the scene. Hold still", "aimRing": "Angle guide · aim at the ring",
        "framing": "AI framing, zooming in…", "alignFrame": "Line up with the frame", "aiDoneHint": "AI framing done ✓",
        "backoff": "Step back a little", "holdLevel": "Hold the phone level",
        "closerBtn": "Closer", "exitBtn": "Exit framing",
        "vCenter": "centered", "vThirdL": "left third", "vThirdR": "right third", "vLeftTop": "upper-left third",
        "vRightTop": "upper-right third", "vLeftBottom": "lower-left third", "vRightBottom": "lower-right third",
        "vHzLow": "horizon low", "vHzHigh": "horizon high",
        "sc_portrait": "Portrait", "sc_group": "Group", "sc_pet": "Pet", "sc_food": "Food & still life", "sc_vehicle": "Vehicle",
        "sc_street": "Street", "sc_people": "People", "sc_architecture": "Architecture", "sc_landscape": "Landscape",
        "sc_plants": "Plants", "sc_night": "Night", "sc_general": "Everyday",
    ]

    static let zh: [String: String] = [
        "photo": "拍照", "video": "录像", "shoot": "拍照", "flip": "切换前后摄像头", "lastPhoto": "查看上一张",
        "filtersLabel": "滤镜", "adjust": "参数调节", "settings": "设置", "done": "完成", "back": "返回拍摄", "on": "开",
        "flash": "闪光灯", "flash_off": "闪光灯：关", "flash_auto": "闪光灯：自动", "flash_on": "闪光灯：开",
        "timerOn": "定时 %d 秒", "timerOff": "定时：关",
        "autoShoot": "构图到位自动拍", "autoOn": "到位自动拍：开", "autoOff": "到位自动拍：关",
        "modeAuto": "AI 构图开", "modeOffToast": "AI 构图关",
        "tlMode": "构图", "tlEv": "曝光", "tlWb": "白平衡", "wbAuto": "自动", "videoFormat": "录像格式", "live": "实况", "liveOn": "实况 开", "liveOff": "实况 关", "liveFail": "实况没存成，已存为普通照片", "tlRatio": "画幅", "tlTimer": "定时", "tlImport": "导入",
        "importing": "正在处理照片…", "importFail": "这张照片打不开", "noRecord": "录像启动失败",
        "saveFail": "拍照失败", "noPhotoPerm": "请在 设置 里允许访问照片，才能保存", "savedToPhotos": "已存到系统相册",
        "strength": "滤镜强度", "exposure": "曝光", "contrast": "对比", "saturation": "饱和",
        "temp": "色温", "tint": "色调", "highlights": "高光", "shadows": "阴影", "sharpness": "锐度",
        "fade": "褪色", "grain": "颗粒", "vignette": "暗角", "edReset": "重置",
        "p0": "原片", "p1": "洛杉矶", "p2": "复古胶片", "p3": "赛博朋克", "p4": "曼哈顿", "p5": "暗调", "p6": "光影", "p7": "晴空",
        "stTone": "影调", "stColor": "颜色", "stIntensity": "强度",
        "stLight": "亮", "stDark": "暗", "stMuted": "淡", "stRich": "浓",
        "sectCompose": "构图", "optGrid": "三分线网格", "optLevel": "水平仪",
        "optAutoFrame": "AI 自动取景", "optAutoFrameSub": "识别到主体后自动放大，并移到最佳构图位置",
        "sectCamera": "相机", "optMaxRes": "最高像素",
        "optMaxResSub": "拍照时用单颗镜头，每颗都拍它能拍的最高像素。切换镜头会停顿约 0.3 秒，取景可能变成 30 帧。开启后不能拍实况",
        "lastPhotoRes": "上一张照片：", "sectApp": "外观", "theme": "主题", "light": "浅色", "dark": "深色", "language": "语言",
        "searching": "寻找主体中…", "noSubject": "没识别到主体，点一下画面来指定",
        "analyzing": "AI 正在分析画面，请稳住手机", "aimRing": "拍照角度引导 · 对准圆环",
        "framing": "AI 推荐构图，正在拉近…", "alignFrame": "移动手机，对齐取景框", "aiDoneHint": "AI 构图完成 ✓",
        "backoff": "后退一点", "holdLevel": "扶正手机，保持水平",
        "closerBtn": "继续拉近", "exitBtn": "退出构图",
        "vCenter": "居中", "vThirdL": "左三分", "vThirdR": "右三分", "vLeftTop": "左上三分点",
        "vRightTop": "右上三分点", "vLeftBottom": "左下三分点", "vRightBottom": "右下三分点",
        "vHzLow": "地平线放下三分", "vHzHigh": "地平线放上三分",
        "sc_portrait": "人像", "sc_group": "合影", "sc_pet": "宠物", "sc_food": "美食静物", "sc_vehicle": "交通工具",
        "sc_street": "街道", "sc_people": "人物", "sc_architecture": "建筑", "sc_landscape": "风景",
        "sc_plants": "植物", "sc_night": "夜景", "sc_general": "日常",
    ]
}
