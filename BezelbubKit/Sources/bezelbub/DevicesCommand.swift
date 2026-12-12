import ArgumentParser
import BezelbubKit
import Foundation

struct Devices: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "devices",
        abstract: "List device ids, colors, and screen sizes; optionally filter to an input's matches.",
        discussion: """
        Examples:
          bezelbub devices                          # full catalog, human-readable
          bezelbub devices --json                   # full catalog, machine-readable
          bezelbub devices --input shot.png         # which devices fit this screenshot?
          bezelbub devices --input demo.mp4         # which devices fit this recording?
          bezelbub devices --dimensions 1206x2622   # same, without a file on disk

        When filtering, iPhones/iPads match when their screen pixel size equals \
        the query (±1px). Display devices (Macs, iMac, Studio Display, Apple TV) \
        are captured at one size per macOS display-zoom setting; those sizes are \
        known per model, so a query at one of them identifies the model exactly \
        (±1px), and any other size falls back to matching by aspect ratio. Either \
        way the screenshot is rescaled to the bezel's screen when framed. If \
        nothing matches, the nearest devices by aspect ratio are shown instead \
        (in JSON, under "nearest"). Filtering exits 0 either way; an empty \
        "matches" array is the signal, not the exit code.
        """
    )

    @Option(help: "Filter to devices whose screen matches this screenshot's or video's pixel size.")
    var input: String?

    @Option(help: "Filter to devices matching a pixel size like 1206x2622 (width x height).")
    var dimensions: String?

    @Flag(help: "Emit JSON instead of human-readable text.")
    var json = false

    func validate() throws {
        if input != nil && dimensions != nil {
            throw ValidationError("Pass --input or --dimensions, not both.")
        }
    }

    func run() async throws {
        let devices = DeviceCatalog.hydrated()

        if let size = try await querySize() {
            try listMatches(for: size, in: devices)
            return
        }

        if json {
            print(try JSON.string(devices.map(DeviceInfo.init)))
            return
        }

        for device in devices {
            let orientation = !device.hasPortraitBezel ? "landscape"
                : device.hasLandscapeBezel ? "portrait + landscape" : "portrait"
            let colors = device.colors.map(\.id).joined(separator: ", ")
            print(device.id)
            print("    name:    \(device.displayName)")
            print("    colors:  \(colors)  (default: \(device.defaultColor.id))")
            print("    orient:  \(orientation)")
            if let region = device.screenRegion {
                print("    screen:  \(Int(region.width))×\(Int(region.height)) px")
            }
        }
    }

    /// The pixel size to filter by, from `--input` or `--dimensions`; nil when
    /// neither flag is set (full listing).
    private func querySize() async throws -> (width: Int, height: Int)? {
        if let input {
            if case .video = InputKind(path: input) {
                let (_, width, height) = try await loadInputVideo(atPath: input)
                return (width, height)
            }
            let image = try loadInputImage(atPath: input)
            return (image.width, image.height)
        }
        if let dimensions {
            guard let size = parseDimensions(dimensions) else {
                throw fail(
                    "Invalid --dimensions '\(dimensions)'. Use WIDTHxHEIGHT, e.g. 1206x2622.",
                    code: .usage
                )
            }
            return size
        }
        return nil
    }

    private func listMatches(for size: (width: Int, height: Int), in devices: [DeviceDefinition]) throws {
        let matches = DeviceMatcher.match(
            screenshotWidth: size.width,
            screenshotHeight: size.height,
            devices: devices
        )
        let nearest = matches.isEmpty
            ? DeviceMatcher.nearest(
                screenshotWidth: size.width,
                screenshotHeight: size.height,
                devices: devices
            ).map(\.device)
            : []

        if json {
            let result = DeviceMatchResult(
                width: size.width,
                height: size.height,
                matches: matches.map { DeviceInfo($0.device) },
                nearest: nearest.map(DeviceInfo.init)
            )
            print(try JSON.string(result))
            return
        }

        if matches.isEmpty {
            print("No device screen matches \(size.width)×\(size.height) px. Nearest by aspect ratio:")
            print(deviceList(nearest))
            return
        }

        let exact = matches.filter { !$0.matchedByAspectRatio }.map(\.device)
        let byAspect = matches.filter(\.matchedByAspectRatio).map(\.device)
        if !exact.isEmpty {
            print("Devices that capture at exactly \(size.width)×\(size.height) px:")
            print(deviceList(exact))
        }
        if !byAspect.isEmpty {
            print(
                "Devices matching \(size.width)×\(size.height) px by aspect ratio "
                    + "(the screenshot is rescaled to the screen when framed):"
            )
            print(deviceList(byAspect))
        }
    }
}
