import BezelbubKit
import SwiftUI
import CoreGraphics
import ImageIO
#if !SHARE_EXTENSION
import AVFoundation
import BezelbubVideoKit
#endif
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

@Observable
final class AppState {
    var devices: [DeviceDefinition] = []
    var selectedDevice: DeviceDefinition?
    var selectedColor: DeviceColor?
    var isLandscape = false
    var screenshotImage: CGImage?
    var compositedImage: CGImage?
    var matches: [DeviceMatcher.Match] = []
    var errorMessage: String?
    var isCompositing = false
    /// True once any file has been handed to `processFile` (Finder/Dock drop at
    /// launch, open panel, paste, drag). The macOS launch-time open panel checks
    /// this rather than the image slot, since a video load leaves the image slot
    /// empty — which used to show the panel on top of a recording dropped on
    /// the app icon.
    private(set) var hasReceivedFile = false

    #if os(macOS)
    // Open panel (modeless, so drag-and-drop still works on the main window)
    @ObservationIgnored private var openPanel: NSOpenPanel?
    #endif
    @ObservationIgnored private var debounceWork: DispatchWorkItem?

    /// Choices offered for padding, as a percent of the bezel's longer side.
    static let paddingChoices: [Double] = [0, 5, 10, 15, 20, 25]
    @ObservationIgnored private static let paddingDefaultsKey = "paddingPercent"
    /// Padding around the device, as a percent of the bezel's longer side.
    /// Remembered across launches; applies to images and video alike.
    var paddingPercent: Double = AppState.storedPaddingPercent() {
        didSet { UserDefaults.standard.set(paddingPercent, forKey: Self.paddingDefaultsKey) }
    }

    // Image background (session-only, like the video background). Transparent
    // by default so an image export is unchanged until the user picks a color.
    var imageBackgroundColor: Color = .white
    var imageBackgroundTransparent = true

    #if !SHARE_EXTENSION
    // Video state
    var videoAsset: AVAsset?
    var videoURL: URL?
    var isExporting = false
    var exportProgress: Double = 0
    var videoRotation: Int = 0  // Extra rotation in degrees (0, 90, 180, 270)
    var videoBackgroundColor: Color = .white
    // Session-only (not persisted): exports HEVC-with-alpha .mov when true.
    var videoBackgroundTransparent = false
    var isVideoMode: Bool { videoAsset != nil }

    /// The background controls edit whichever mode is showing: images and
    /// videos keep separate settings because their defaults differ.
    var backgroundColor: Color {
        get { isVideoMode ? videoBackgroundColor : imageBackgroundColor }
        set {
            if isVideoMode { videoBackgroundColor = newValue } else { imageBackgroundColor = newValue }
        }
    }

    var backgroundTransparent: Bool {
        get { isVideoMode ? videoBackgroundTransparent : imageBackgroundTransparent }
        set {
            if isVideoMode {
                videoBackgroundTransparent = newValue
            } else {
                imageBackgroundTransparent = newValue
            }
        }
    }
    #endif
    var sourceFileName: String?
    var sourceDirectoryURL: URL?

    private static func storedPaddingPercent() -> Double {
        let stored = UserDefaults.standard.double(forKey: paddingDefaultsKey)
        return paddingChoices.contains(stored) ? stored : 0
    }

    init() {
        devices = ScreenRegionDetector.detectAll(devices: DeviceCatalog.allDevices)

        #if DEBUG
        // Verify every bezel has a precomputed screen region
        let regions = ScreenRegionDetector.bundledRegions
        for device in devices {
            for color in device.colors {
                if device.hasLandscapeBezel {
                    let landscapeFileName = device.bezelFileName(color: color, landscape: true)
                    assert(regions[landscapeFileName] != nil,
                           "Missing precomputed screen region for \(landscapeFileName)")
                }
                if device.hasPortraitBezel {
                    let portraitFileName = device.bezelFileName(color: color, landscape: false)
                    assert(regions[portraitFileName] != nil,
                           "Missing precomputed screen region for \(portraitFileName)")
                }
            }
        }
        #endif
    }

    func processFile(url: URL) {
        hasReceivedFile = true
        #if os(macOS)
        dismissOpenPanel()
        #endif
        sourceFileName = url.deletingPathExtension().lastPathComponent
        sourceDirectoryURL = url.deletingLastPathComponent()

        #if !SHARE_EXTENSION
        let ext = url.pathExtension.lowercased()
        if ["mov", "mp4", "m4v"].contains(ext) {
            processVideo(url: url)
        } else {
            processImage(url: url)
        }
        #else
        processImage(url: url)
        #endif
    }

    #if os(macOS)
    func showOpenPanel() {
        if let existing = openPanel {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .movie, .mpeg4Movie]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        openPanel = panel

        panel.begin { [weak self] response in
            guard let self else { return }
            self.openPanel = nil
            if response == .OK, let url = panel.url {
                self.processFile(url: url)
            }
        }
    }

    func dismissOpenPanel() {
        openPanel?.cancel(nil)
        openPanel = nil
    }

    func pasteImage() {
        let pasteboard = NSPasteboard.general

        // Prefer a file URL on the pasteboard (e.g. a file copied in Finder),
        // mirroring how handleDrop routes .fileURL through processFile.
        if let url = pasteboard.readObjects(forClasses: [NSURL.self], options: nil)?.first as? URL,
           url.isFileURL {
            processFile(url: url)
            return
        }

        // Otherwise read raw image data from the pasteboard.
        if let image = NSImage(pasteboard: pasteboard),
           let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            processImage(cgImage: cgImage)
            return
        }

        errorMessage = "No image found in the clipboard. Copy a screenshot, then paste."
    }
    #endif

    #if !SHARE_EXTENSION
    private func stopVideoAccess() {
        videoURL?.stopAccessingSecurityScopedResource()
        videoURL = nil
    }
    #endif

    func processImage(url: URL) {
        #if !SHARE_EXTENSION
        // Clear video state
        videoAsset = nil
        stopVideoAccess()
        #endif

        let didStartAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess { url.stopAccessingSecurityScopedResource() }
        }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            errorMessage = "Couldn't read this image. Try dragging it from Finder, or use File > Open."
            return
        }

        // Force-realize pixel data while security-scoped access is still active.
        // CGImage loads data lazily, so without this the sandbox revokes access
        // before the background compositing thread reads the pixels.
        // Always draw into sRGB — CGContext doesn't support indexed color
        // spaces, which "optimized" palette PNGs use.
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil, width: image.width, height: image.height,
                  bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let realized = ({ () -> CGImage? in
                  ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                  return ctx.makeImage()
              })()
        else {
            errorMessage = "Couldn't read this image. Try dragging it from Finder, or use File > Open."
            return
        }

        screenshotImage = realized
        errorMessage = nil

        let w = image.width
        let h = image.height

        matches = DeviceMatcher.match(screenshotWidth: w, screenshotHeight: h, devices: devices)

        if matches.isEmpty {
            errorMessage = "No matching device found for \(w)\u{00d7}\(h) screenshot."
            compositedImage = nil
            selectedDevice = nil
            selectedColor = nil
            return
        }

        selectMatchRetainingPreferences()
    }

    func processImage(cgImage: CGImage) {
        #if !SHARE_EXTENSION
        // Clear video state
        videoAsset = nil
        stopVideoAccess()
        #endif

        screenshotImage = cgImage
        errorMessage = nil
        sourceFileName = nil
        sourceDirectoryURL = nil

        let w = cgImage.width
        let h = cgImage.height

        matches = DeviceMatcher.match(screenshotWidth: w, screenshotHeight: h, devices: devices)

        if matches.isEmpty {
            errorMessage = "No matching device found for \(w)\u{00d7}\(h) screenshot."
            compositedImage = nil
            selectedDevice = nil
            selectedColor = nil
            return
        }

        selectMatchRetainingPreferences()
    }

    /// Picks a match from the current `matches`, preferring the device and color
    /// the user already had selected so that loading a new screenshot doesn't
    /// reset their framing choices. Falls back to the first match / default color
    /// when the previous selection isn't valid for the new screenshot.
    private func selectMatchRetainingPreferences() {
        let previousDeviceID = selectedDevice?.id
        let previousColorID = selectedColor?.id

        let match = matches.first { $0.device.id == previousDeviceID } ?? matches[0]

        selectedDevice = match.device
        isLandscape = match.isLandscape
        if let previousColorID,
           let retained = match.device.colors.first(where: { $0.id == previousColorID }) {
            selectedColor = retained
        } else {
            selectedColor = match.device.defaultColor
        }
        recomposite()
    }

    #if !SHARE_EXTENSION
    private func processVideo(url: URL) {
        // Clear image state
        screenshotImage = nil
        compositedImage = nil
        videoRotation = 0

        // Release previous video's security-scoped access before starting new one
        stopVideoAccess()
        _ = url.startAccessingSecurityScopedResource()
        videoURL = url
        errorMessage = nil

        let asset = AVURLAsset(url: url)
        videoAsset = asset

        Task { @MainActor in
            await updateVideoMatch()
        }
    }

    func rotateVideo(clockwise: Bool) {
        videoRotation = (videoRotation + (clockwise ? 90 : 270)) % 360
        Task { @MainActor in
            await updateVideoMatch()
        }
    }

    private func updateVideoMatch() async {
        guard let asset = videoAsset else { return }

        do {
            let baseDims = try await VideoFrameCompositor.videoDimensions(asset: asset)

            // Swap dimensions for 90/270 degree extra rotation
            let swapped = videoRotation == 90 || videoRotation == 270
            let w = swapped ? baseDims.height : baseDims.width
            let h = swapped ? baseDims.width : baseDims.height

            matches = DeviceMatcher.match(
                screenshotWidth: w,
                screenshotHeight: h,
                devices: devices
            )

            if matches.isEmpty {
                errorMessage = "No matching device found for \(w)\u{00d7}\(h) video."
                selectedDevice = nil
                selectedColor = nil
                compositedImage = nil
                return
            }

            let match = matches[0]
            selectedDevice = match.device
            isLandscape = match.isLandscape
            selectedColor = match.device.defaultColor
            errorMessage = nil

            // Extract first frame and apply extra rotation for preview
            var frame = try await VideoFrameCompositor.firstFrame(asset: asset)
            if videoRotation != 0 {
                if let rotated = VideoFrameCompositor.rotateImage(frame, byDegrees: videoRotation) {
                    frame = rotated
                }
            }
            screenshotImage = frame
            recomposite()
        } catch {
            errorMessage = "Could not load video: \(error.localizedDescription)"
        }
    }
    #endif

    func selectDevice(_ device: DeviceDefinition, isLandscape: Bool) {
        selectedDevice = device
        self.isLandscape = isLandscape
        selectedColor = device.defaultColor
        recomposite()
    }

    func selectColor(_ color: DeviceColor) {
        selectedColor = color
        recomposite()
    }

    func recompositeDebounced() {
        debounceWork?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.recomposite()
        }
        debounceWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: item)
    }

    private func sRGBColor(_ color: Color) -> CGColor {
        #if os(macOS)
        return NSColor(color).usingColorSpace(.sRGB)?.cgColor
            ?? CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        #elseif os(iOS)
        return UIColor(color).cgColor
        #endif
    }

    func recomposite() {
        guard let screenshot = screenshotImage,
              let device = selectedDevice,
              let color = selectedColor
        else { return }

        isCompositing = true
        let landscape = isLandscape
        #if !SHARE_EXTENSION
        // A transparent background composites with a nil fill in either mode.
        let bgColor: CGColor? = backgroundTransparent ? nil : sRGBColor(backgroundColor)
        #else
        let bgColor: CGColor? = imageBackgroundTransparent ? nil : sRGBColor(imageBackgroundColor)
        #endif
        let padding = FramePadding.percent(paddingPercent)
        #if os(macOS)
        let compositingQoS = DispatchQoS.QoSClass.userInitiated
        #else
        let compositingQoS = DispatchQoS.QoSClass.utility
        #endif
        DispatchQueue.global(qos: compositingQoS).async { [weak self] in
            let result = FrameCompositor.composite(
                screenshot: screenshot,
                device: device,
                color: color,
                isLandscape: landscape,
                backgroundColor: bgColor,
                padding: padding
            )
            DispatchQueue.main.async {
                self?.compositedImage = result
                self?.isCompositing = false
                if result == nil {
                    self?.errorMessage = "Failed to composite image."
                }
            }
        }
    }

    #if !SHARE_EXTENSION
    func exportVideo(to outputURL: URL, size: CGSize? = nil, exportPreset: String? = nil) {
        guard let asset = videoAsset,
              let device = selectedDevice,
              let color = selectedColor
        else { return }

        isExporting = true
        exportProgress = 0
        let landscape = isLandscape
        let rotation = videoRotation
        let background: VideoBackground = videoBackgroundTransparent
            ? .transparent : .color(sRGBColor(videoBackgroundColor))
        let padding = FramePadding.percent(paddingPercent)

        Task { @MainActor in
            do {
                try await VideoFrameCompositor.export(
                    asset: asset,
                    device: device,
                    color: color,
                    isLandscape: landscape,
                    extraRotation: rotation,
                    background: background,
                    padding: padding,
                    outputURL: outputURL,
                    outputSize: size,
                    exportPreset: exportPreset
                ) { [weak self] progress in
                    self?.exportProgress = progress
                }
                isExporting = false
            } catch {
                isExporting = false
                errorMessage = "Export failed: \(error.localizedDescription)"
            }
        }
    }
    #endif
}
