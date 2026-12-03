import CoreGraphics
import Foundation

/// ① 场景识别：从小图算画面特征，再结合识别到的主体和分类标签判断场景。
/// 算法从网页版 app.js 的 analyzeScene / classify 原样移植。
enum SceneAnalyzer {

    // MARK: 画面特征

    static func features(r R: [Float], g G: [Float], b B: [Float], width W: Int, height H: Int) -> SceneFeatures {
        let n = W * H
        var f = SceneFeatures()
        guard n > 0, R.count == n, G.count == n, B.count == n, W > 2, H > 2 else { return f }
        var L = [Float](repeating: 0, count: n), S = [Float](repeating: 0, count: n)
        var M = [Float](repeating: 0, count: n), GX = [Float](repeating: 0, count: n), GY = [Float](repeating: 0, count: n)
        var mean: Float = 0, green: Float = 0, mr: Float = 0, mg: Float = 0, mb: Float = 0
        for i in 0..<n {
            let r = R[i], g = G[i], b = B[i]
            let mx = max(r, g, b), mn = min(r, g, b)
            L[i] = 0.299 * r + 0.587 * g + 0.114 * b
            S[i] = mx > 0.02 ? (mx - mn) / mx : 0
            mean += L[i]; mr += r; mg += g; mb += b
            if g > r * 1.05 && g > b && S[i] > 0.18 && L[i] > 0.08 && L[i] < 0.85 { green += 1 }
        }
        let fn = Float(n)
        mean /= fn; mr /= fn; mg /= fn; mb /= fn; green /= fn

        var edge: Float = 0
        for y in 1..<(H - 1) {
            for x in 1..<(W - 1) {
                let i = y * W + x
                let gx = (L[i - W + 1] + 2 * L[i + 1] + L[i + W + 1]) - (L[i - W - 1] + 2 * L[i - 1] + L[i + W - 1])
                let gy = (L[i + W - 1] + 2 * L[i + W] + L[i + W + 1]) - (L[i - W - 1] + 2 * L[i - W] + L[i - W + 1])
                GX[i] = gx; GY[i] = gy; M[i] = (gx * gx + gy * gy).squareRoot(); edge += M[i]
            }
        }
        edge /= fn

        // 天空：每一列从顶部往下连续"像天空"的像素（偏蓝，或很亮很淡，而且纹理少）
        func skyLike(_ i: Int) -> Bool {
            M[i] < 0.25 && ((B[i] > R[i] * 1.02 && B[i] >= G[i] * 0.92 && L[i] > 0.38) || (L[i] > 0.75 && S[i] < 0.2))
        }
        var sky: Float = 0
        var pts: [(CGFloat, CGFloat)] = []
        for x in 0..<W {
            var y = 0
            while y < H && skyLike(y * W + x) { y += 1 }
            sky += Float(y)
            if y >= 2 && y <= H - 3 { pts.append(((CGFloat(x) + 0.5) / CGFloat(W), CGFloat(y) / CGFloat(H))) }
        }
        sky /= fn

        // 地平线：天空下沿拟合成一条直线，够直才算
        var horizon: Horizon?
        if CGFloat(pts.count) > CGFloat(W) * 0.55 && sky > 0.05 && sky < 0.85 {
            func fit(_ P: [(CGFloat, CGFloat)]) -> (CGFloat, CGFloat) {
                var sx: CGFloat = 0, sy: CGFloat = 0, sxx: CGFloat = 0, sxy: CGFloat = 0
                for (x, y) in P { sx += x; sy += y; sxx += x * x; sxy += x * y }
                let k = CGFloat(P.count)
                let b = (k * sxy - sx * sy) / max(1e-6, k * sxx - sx * sx)
                return ((sy - b * sx) / k, b)
            }
            var P = pts
            var (a, b) = fit(P)
            for _ in 0..<3 {
                let res = P.map { abs($0.1 - a - b * $0.0) }.sorted()
                let cut = max(0.03, res[Int(Double(res.count) * 0.6)] * 2)
                P = pts.filter { abs($0.1 - a - b * $0.0) < cut }
                if P.count < 4 { break }
                (a, b) = fit(P)
            }
            var e: CGFloat = 0
            for (x, y) in P { e += pow(y - a - b * x, 2) }
            e = (e / CGFloat(max(1, P.count))).squareRoot()
            if CGFloat(P.count) > CGFloat(W) * 0.5 && e < 0.03 && abs(b) < 0.5 {
                horizon = Horizon(y: a + b * 0.5, slope: b, angle: atan(b * CGFloat(H) / CGFloat(W)) * 180 / .pi)
            }
        }

        // 竖直线条（建筑、门窗、柱子）：一列里很多行都是竖向边缘
        var vlines = 0
        var prev = false
        for x in 1..<(W - 1) {
            var c = 0
            for y in 1..<(H - 1) {
                let i = y * W + x
                if abs(GX[i]) > 0.15 && abs(GX[i]) > 2 * abs(GY[i]) { c += 1 }
            }
            let on = Float(c) > Float(H - 2) * 0.35
            if on && !prev { vlines += 1 }
            prev = on
        }

        // 左右对称程度
        var sd: Float = 0
        for y in 0..<H { for x in 0..<(W / 2) { sd += abs(L[y * W + x] - L[y * W + W - 1 - x]) } }
        let sym = max(0, 1 - sd / (fn / 2) / 0.12)

        // 视觉重心：和整体颜色差别越大、纹理越多的地方越"重"
        var wx: Float = 0, wy: Float = 0, ws: Float = 0
        var weights = [Float](repeating: 0, count: n)
        for y in 0..<H {
            for x in 0..<W {
                let i = y * W + x
                let dr = R[i] - mr, dg = G[i] - mg, db = B[i] - mb
                let w = (dr * dr + dg * dg + db * db).squareRoot() + M[i] * 0.5
                weights[i] = w
                wx += w * (Float(x) + 0.5) / Float(W); wy += w * (Float(y) + 0.5) / Float(H); ws += w
            }
        }
        let bx = ws > 0 ? wx / ws : 0.5, by = ws > 0 ? wy / ws : 0.5
        // 视觉焦点是否集中：重量分布越散（满屏都是东西）越不集中
        var vr: Float = 0
        for y in 0..<H {
            for x in 0..<W {
                let i = y * W + x
                let dx = (Float(x) + 0.5) / Float(W) - bx, dy = (Float(y) + 0.5) / Float(H) - by
                vr += weights[i] * (dx * dx + dy * dy)
            }
        }
        let spread = (ws > 0 ? vr / ws : 0.17).squareRoot()
        let focus = max(0, min(1, (0.38 - spread) / 0.14))
        let sorted = L.sorted()

        f.width = W; f.height = H
        f.r = R; f.g = G; f.b = B; f.lum = L
        f.mean = CGFloat(mean); f.green = CGFloat(green); f.edge = CGFloat(edge); f.sky = CGFloat(sky)
        f.horizon = horizon; f.vlines = vlines; f.symmetry = CGFloat(sym); f.focus = CGFloat(focus)
        f.bx = CGFloat(bx); f.by = CGFloat(by)
        f.p5 = CGFloat(sorted[Int(Float(n) * 0.05)]); f.p95 = CGFloat(sorted[min(n - 1, Int(Float(n) * 0.95))])
        return f
    }

    /// 某个区域的平均亮度（判断逆光人脸用）
    static func regionLuminance(_ f: SceneFeatures, _ r: CGRect) -> CGFloat {
        guard f.width > 0 else { return f.mean }
        let x0 = max(0, Int((r.minX * CGFloat(f.width)).rounded(.down))), x1 = min(f.width - 1, Int((r.maxX * CGFloat(f.width)).rounded(.up)))
        let y0 = max(0, Int((r.minY * CGFloat(f.height)).rounded(.down))), y1 = min(f.height - 1, Int((r.maxY * CGFloat(f.height)).rounded(.up)))
        guard x1 >= x0, y1 >= y0 else { return f.mean }
        var s: Float = 0, k = 0
        for y in y0...y1 { for x in x0...x1 { s += f.lum[y * f.width + x]; k += 1 } }
        return k > 0 ? CGFloat(s / Float(k)) : f.mean
    }

    // MARK: 场景分类

    static let vehicleLabels: Set<String> = ["vehicle", "car", "bicycle", "motorcycle", "boat", "bus", "train", "truck", "aircraft", "airplane", "automobile", "scooter"]
    static let foodLabels: Set<String> = ["food", "dessert", "drink", "beverage", "coffee", "cake", "fruit", "baked_goods", "meal", "dish", "tableware", "cup", "bottle", "vase", "book", "flower_arrangement"]
    static let plantLabels: Set<String> = ["plant", "flower", "tree", "foliage", "houseplant", "grass", "garden"]

    static func has(_ labels: Set<String>, _ group: Set<String>) -> Bool {
        labels.contains { l in group.contains(l) || group.contains(where: { l.hasPrefix($0 + "_") }) }
    }

    /// 识别结果 + 画面特征 → 场景和画面元素
    static func classify(features f: SceneFeatures, candidates cs: [Subject], labels: Set<String>) -> SceneInfo {
        let faces = cs.filter { $0.kind == .face }
        let bigFace = faces.contains { $0.area > 0.004 }
        let persons = cs.filter { $0.kind == .person }
        let animals = cs.filter { $0.kind == .animal }
        let vehicles = cs.filter { $0.label == "vehicle" }
        let food = cs.filter { $0.label == "food" && $0.area > 0.02 }
        let plant = has(labels, plantLabels)
        var el: [String] = []
        if !faces.isEmpty || !persons.isEmpty { el.append("elPeople") }
        if f.sky > 0.08 { el.append("elSky") }
        if f.green > 0.15 || plant { el.append("elPlant") }
        if f.vlines >= 2 { el.append("elBuilding") }
        if !vehicles.isEmpty || persons.count >= 3 { el.append("elStreet") }
        if !animals.isEmpty { el.append("elAnimal") }
        if !food.isEmpty { el.append("elFood") }
        if f.mean < 0.16 { el.append("elNight") }

        let key: SceneKey
        if cs.contains(where: { $0.kind == .group }) { key = .group }
        else if bigFace || persons.contains(where: { $0.h > 0.45 }) { key = .portrait }
        else if !animals.isEmpty { key = .pet }
        else if !food.isEmpty { key = .food }
        else if !vehicles.isEmpty && persons.isEmpty { key = .vehicle }
        else if !vehicles.isEmpty || persons.count >= 3 { key = .street }
        else if !persons.isEmpty { key = .people }
        else if f.mean < 0.16 { key = .night }
        else if f.horizon != nil && f.sky > 0.1 { key = .landscape }
        else if f.vlines >= 2 || (f.symmetry > 0.8 && f.vlines >= 1) { key = .architecture }
        else if f.green > 0.3 || plant { key = .plants }
        else if f.sky > 0.25 { key = .landscape }
        else { key = .general }
        return SceneInfo(key: key, elements: el)
    }
}
