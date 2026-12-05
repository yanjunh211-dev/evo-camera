import Photos

/// 存到系统相册（只申请"添加照片"权限，不读取用户相册）
enum PhotoLibrary {
    enum SaveError: Error { case denied }

    static func ensureAccess() async -> Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .authorized || status == .limited { return true }
        if status == .notDetermined {
            let s = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            return s == .authorized || s == .limited
        }
        return false
    }

    static func savePhoto(_ data: Data) async throws {
        guard await ensureAccess() else { throw SaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }

    static func saveVideo(_ url: URL) async throws {
        guard await ensureAccess() else { throw SaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            let opts = PHAssetResourceCreationOptions()
            opts.shouldMoveFile = false
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: opts)
        }
    }
}
