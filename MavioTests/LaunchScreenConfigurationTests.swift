import CryptoKit
import Foundation
import ImageIO
import XCTest

final class LaunchScreenConfigurationTests: XCTestCase {
    private let logoName = "launch_volosophy_logo"

    func testSourceTreeContainsNoRemoteLanhuURLs() throws {
        let fileManager = FileManager.default
        let resourceKeys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey]
        let enumerator = try XCTUnwrap(
            fileManager.enumerator(
                at: repositoryRoot,
                includingPropertiesForKeys: resourceKeys,
                options: []
            )
        )
        let secureScheme = ["https", "://"].joined()
        let forbiddenPrefixes = [
            secureScheme + ["lanhuapp", ".com"].joined(),
            secureScheme + "lanhu-oss"
        ]
        let rootPrefix = repositoryRoot.path + "/"
        var matches: [String] = []

        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: Set(resourceKeys))
            let relativePath = fileURL.path.replacingOccurrences(of: rootPrefix, with: "")
            if [".git", ".superpowers"].contains(relativePath.split(separator: "/").first.map(String.init)) {
                if values.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            guard values.isRegularFile == true,
                  let source = try? String(contentsOf: fileURL, encoding: .utf8),
                  forbiddenPrefixes.contains(where: source.contains)
            else { continue }

            matches.append(relativePath)
        }

        XCTAssertTrue(
            matches.isEmpty,
            "Remote Lanhu URLs remain in: \(matches.sorted().joined(separator: ", "))"
        )
    }

    func testProductVerifierUsesGitTrackedRemoteLanhuURLGuard() throws {
        let script = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Scripts/verify-ios-launch-products.sh"),
            encoding: .utf8
        )

        XCTAssertTrue(script.contains("git grep"))
        XCTAssertTrue(script.contains("lanhuapp[.]com"))
        XCTAssertTrue(script.contains("lanhu-oss"))
        XCTAssertFalse(script.contains(":(exclude).superpowers/**"))
        XCTAssertTrue(script.contains("tracked remote Lanhu URLs"))
    }

    func testLaunchLogoDeclaresExactIOSScalesAndPixelSizes() throws {
        let imageSet = repositoryRoot
            .appendingPathComponent("Mavio/Assets.xcassets")
            .appendingPathComponent("\(logoName).imageset")
        let contents = try Data(contentsOf: imageSet.appendingPathComponent("Contents.json"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: contents) as? [String: Any])
        let images = try XCTUnwrap(catalog["images"] as? [[String: String]])
        let expected: [(rendition: LogoRendition, width: Int, height: Int)] = [
            (LogoRendition(filename: "launch_volosophy_logo.png", idiom: "universal", scale: "1x"), 154, 112),
            (LogoRendition(filename: "launch_volosophy_logo@2x.png", idiom: "universal", scale: "2x"), 308, 224),
            (LogoRendition(filename: "launch_volosophy_logo@3x.png", idiom: "universal", scale: "3x"), 462, 336)
        ]
        let approvedSHA256ByFilename = [
            "launch_volosophy_logo.png": "2b66ad7f56c6660c336ae85a2b3aee0451c903ad641fe8e7ff0db7fc95c2bd35",
            "launch_volosophy_logo@2x.png": "c9a11928b17fc10c8db6e216306c93e4fd1435819494b486b075556dc1d225e9",
            "launch_volosophy_logo@3x.png": "f307ef3f02e66b4a61d84761d9317755f2024cc8e34195ba394163fcb136536e"
        ]
        let actual = try images.map {
            LogoRendition(
                filename: try XCTUnwrap($0["filename"]),
                idiom: try XCTUnwrap($0["idiom"]),
                scale: try XCTUnwrap($0["scale"])
            )
        }

        XCTAssertEqual(images.count, 3)
        XCTAssertEqual(Set(actual), Set(expected.map(\.rendition)))
        XCTAssertEqual(Set(approvedSHA256ByFilename.keys), Set(expected.map(\.rendition.filename)))

        for (rendition, width, height) in expected {
            let file = imageSet.appendingPathComponent(rendition.filename)
            let data = try Data(contentsOf: file)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            XCTAssertEqual(digest, approvedSHA256ByFilename[rendition.filename], rendition.filename)

            let source = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL, nil))
            let properties = try XCTUnwrap(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            )
            XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, width)
            XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, height)
        }
    }

    func testLaunchStoryboardUsesSharedBackgroundAndExactFullScreenConstraints() throws {
        let document = try parseXML(
            at: repositoryRoot.appendingPathComponent("Mavio/LaunchScreen.storyboard")
        )
        XCTAssertEqual(document.name, "document")

        let initialViewControllerID = try XCTUnwrap(document.attributes["initialViewController"])
        let viewController = try XCTUnwrap(
            document.descendants(named: "viewController").first {
                $0.attributes["id"] == initialViewControllerID
            },
            "initialViewController must reference an existing view controller"
        )
        let root = try XCTUnwrap(
            viewController.children.first {
                $0.name == "view" && $0.attributes["key"] == "view"
            },
            "initial view controller must own the root view"
        )
        let rootID = try XCTUnwrap(root.attributes["id"])
        let backgroundColor = try XCTUnwrap(
            root.children.first {
                $0.name == "color" && $0.attributes["key"] == "backgroundColor"
            }
        )
        XCTAssertEqual(try XCTUnwrap(Double(try XCTUnwrap(backgroundColor.attributes["white"]))), 0)
        XCTAssertEqual(try XCTUnwrap(Double(try XCTUnwrap(backgroundColor.attributes["alpha"]))), 1)

        let imageViews = root.descendants(named: "imageView")
        let backgrounds = imageViews.filter { $0.attributes["image"] == "login_registration_background" }
        let logos = imageViews.filter { $0.attributes["image"] == logoName }
        XCTAssertEqual(backgrounds.count, 1)
        XCTAssertEqual(logos.count, 1)
        let background = try XCTUnwrap(backgrounds.first)
        let logo = try XCTUnwrap(logos.first)
        let backgroundID = try XCTUnwrap(background.attributes["id"])
        let logoID = try XCTUnwrap(logo.attributes["id"])
        XCTAssertEqual(background.attributes["contentMode"], "scaleAspectFill")
        XCTAssertEqual(background.attributes["clipsSubviews"], "YES")
        XCTAssertEqual(logo.attributes["contentMode"], "scaleAspectFit")

        let constraints = Dictionary(
            grouping: root.descendants(named: "constraint"),
            by: { $0.attributes["identifier"] ?? "" }
        )
        for edge in ["top", "leading", "trailing", "bottom"] {
            let identifier = "launch-background-\(edge)"
            let constraint = try uniqueConstraint(identifier, in: constraints)
            XCTAssertEqual(constraint.attributes["firstItem"], backgroundID, "\(identifier) firstItem")
            XCTAssertEqual(constraint.attributes["firstAttribute"], edge, "\(identifier) firstAttribute")
            XCTAssertEqual(constraint.attributes["secondItem"], rootID, "\(identifier) secondItem")
            XCTAssertEqual(constraint.attributes["secondAttribute"], edge, "\(identifier) secondAttribute")
            XCTAssertTrue(
                constraint.attributes["constant"] == nil || constraint.attributes["constant"] == "0",
                "\(identifier) constant"
            )
        }

        let width = try uniqueConstraint("launch-logo-width", in: constraints)
        XCTAssertEqual(width.attributes["firstItem"], logoID, "launch-logo-width firstItem")
        XCTAssertEqual(width.attributes["firstAttribute"], "width")
        XCTAssertEqual(width.attributes["constant"], "154")
        XCTAssertNil(width.attributes["secondItem"])
        XCTAssertNil(width.attributes["secondAttribute"])

        let height = try uniqueConstraint("launch-logo-height", in: constraints)
        XCTAssertEqual(height.attributes["firstItem"], logoID, "launch-logo-height firstItem")
        XCTAssertEqual(height.attributes["firstAttribute"], "height")
        XCTAssertEqual(height.attributes["constant"], "112")
        XCTAssertNil(height.attributes["secondItem"])
        XCTAssertNil(height.attributes["secondAttribute"])

        let centerX = try uniqueConstraint("launch-logo-center-x", in: constraints)
        XCTAssertEqual(centerX.attributes["firstItem"], logoID, "launch-logo-center-x firstItem")
        XCTAssertEqual(centerX.attributes["firstAttribute"], "centerX")
        XCTAssertEqual(centerX.attributes["secondItem"], rootID)
        XCTAssertEqual(centerX.attributes["secondAttribute"], "centerX")
        XCTAssertTrue(centerX.attributes["constant"] == nil || centerX.attributes["constant"] == "0")

        let centerY = try uniqueConstraint("launch-logo-center-y", in: constraints)
        XCTAssertEqual(centerY.attributes["firstItem"], logoID, "launch-logo-center-y firstItem")
        XCTAssertEqual(centerY.attributes["firstAttribute"], "centerY")
        XCTAssertEqual(centerY.attributes["secondItem"], rootID)
        XCTAssertEqual(centerY.attributes["secondAttribute"], "centerY")
        XCTAssertEqual(centerY.attributes["constant"], "-40")

        let authoredValues = document.descendants.flatMap { $0.attributes.values }
        XCTAssertFalse(authoredValues.contains { $0.localizedCaseInsensitiveContains("home indicator") })
        XCTAssertFalse(
            imageViews.compactMap { $0.attributes["image"] }
                .contains { $0.localizedCaseInsensitiveContains("status_bar") }
        )
    }

    func testDebugAndReleaseReferenceCompiledLaunchStoryboardAndLightStatusBar() throws {
        let debugData = try Data(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio/Info-Debug.plist")
        )
        let debugPlist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: debugData, format: nil) as? [String: Any]
        )
        XCTAssertEqual(debugPlist["UILaunchStoryboardName"] as? String, "LaunchScreen")
        XCTAssertEqual(debugPlist["UIStatusBarStyle"] as? String, "UIStatusBarStyleLightContent")

        let project = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        let objects = try pbxObjects(in: project)
        let mavioTargets = objects.filter {
            $0.body.contains("isa = PBXNativeTarget;") &&
                (try? pbxValue(for: "name", in: $0.body)) == "Mavio"
        }
        let mavioTarget = try XCTUnwrap(mavioTargets.first)
        XCTAssertEqual(mavioTargets.count, 1, "project must contain exactly one Mavio native target")

        let configurationListReference = try XCTUnwrap(
            pbxValue(for: "buildConfigurationList", in: mavioTarget.body)
        )
        let configurationListID = try XCTUnwrap(configurationListReference.split(separator: " ").first.map(String.init))
        let configurationList = try XCTUnwrap(
            objects.first { $0.id == configurationListID && $0.body.contains("isa = XCConfigurationList;") }
        )
        let configurationReferences = try configurationReferences(in: configurationList.body)
        XCTAssertEqual(Set(configurationReferences.keys), ["Debug", "Release"])

        let debugSettings = try buildSettings(
            named: "Debug",
            references: configurationReferences,
            objects: objects
        )
        XCTAssertEqual(try pbxValue(for: "GENERATE_INFOPLIST_FILE", in: debugSettings), "NO")
        XCTAssertEqual(try pbxValue(for: "INFOPLIST_FILE", in: debugSettings), "\"Mavio/Info-Debug.plist\"")
        XCTAssertEqual(
            try pbxValue(for: "INFOPLIST_KEY_UILaunchScreen_Generation", in: debugSettings),
            "NO",
            "Mavio Debug must disable generated launch screens"
        )

        let releaseSettings = try buildSettings(
            named: "Release",
            references: configurationReferences,
            objects: objects
        )
        XCTAssertEqual(try pbxValue(for: "GENERATE_INFOPLIST_FILE", in: releaseSettings), "YES")
        XCTAssertEqual(
            try pbxValue(for: "INFOPLIST_KEY_UILaunchScreen_Generation", in: releaseSettings),
            "NO",
            "Mavio Release must disable generated launch screens"
        )
        XCTAssertEqual(try pbxValue(for: "INFOPLIST_KEY_UILaunchStoryboardName", in: releaseSettings), "LaunchScreen")
        XCTAssertEqual(
            try pbxValue(for: "INFOPLIST_KEY_UIStatusBarStyle", in: releaseSettings),
            "UIStatusBarStyleLightContent"
        )
    }

    func testLaunchReusesOnlyLoginRegistrationBackground() throws {
        let assets = repositoryRoot.appendingPathComponent("Mavio/Assets.xcassets")
        let names = try FileManager.default.contentsOfDirectory(atPath: assets.path)
        XCTAssertEqual(names.filter { $0 == "login_registration_background.imageset" }.count, 1)
        XCTAssertTrue(names.filter {
            $0.localizedCaseInsensitiveContains("launch") &&
            $0.localizedCaseInsensitiveContains("background")
        }.isEmpty)
    }

    private func parseXML(at url: URL) throws -> XMLNode {
        let delegate = XMLTreeParserDelegate()
        let parser = try XCTUnwrap(XMLParser(contentsOf: url))
        parser.delegate = delegate
        guard parser.parse() else {
            throw try XCTUnwrap(parser.parserError)
        }
        return try XCTUnwrap(delegate.root)
    }

    private func uniqueConstraint(
        _ identifier: String,
        in constraints: [String: [XMLNode]]
    ) throws -> XMLNode {
        let matches = constraints[identifier] ?? []
        XCTAssertEqual(matches.count, 1, "\(identifier) must identify exactly one constraint")
        return try XCTUnwrap(matches.first)
    }

    private func pbxObjects(in source: String) throws -> [PBXObject] {
        let regex = try NSRegularExpression(
            pattern: #"(?m)^[ \t]*([A-Za-z0-9]+) /\*[^*\n]*\*/ = \{"#
        )
        return try regex.matches(
            in: source,
            range: NSRange(source.startIndex..., in: source)
        ).map { match in
            let idRange = try XCTUnwrap(Range(match.range(at: 1), in: source))
            let headerRange = try XCTUnwrap(Range(match.range(at: 0), in: source))
            let openingBrace = try XCTUnwrap(source[headerRange].lastIndex(of: "{"))
            return PBXObject(
                id: String(source[idRange]),
                body: try balancedBlock(in: source, openingBrace: openingBrace)
            )
        }
    }

    private func configurationReferences(in configurationList: String) throws -> [String: String] {
        let regex = try NSRegularExpression(
            pattern: #"(?m)^[ \t]*([A-Za-z0-9]+) /\* (Debug|Release) \*/,$"#
        )
        let matches = regex.matches(
            in: configurationList,
            range: NSRange(configurationList.startIndex..., in: configurationList)
        )
        XCTAssertEqual(matches.count, 2, "Mavio configuration list must contain one Debug and one Release")
        return try matches.reduce(into: [:]) { references, match in
            let idRange = try XCTUnwrap(Range(match.range(at: 1), in: configurationList))
            let nameRange = try XCTUnwrap(Range(match.range(at: 2), in: configurationList))
            references[String(configurationList[nameRange])] = String(configurationList[idRange])
        }
    }

    private func buildSettings(
        named name: String,
        references: [String: String],
        objects: [PBXObject]
    ) throws -> String {
        let configurationID = try XCTUnwrap(references[name])
        let configuration = try XCTUnwrap(
            objects.first {
                $0.id == configurationID &&
                    $0.body.contains("isa = XCBuildConfiguration;") &&
                    (try? pbxValue(for: "name", in: $0.body)) == name
            },
            "Mavio \(name) XCBuildConfiguration must match its configuration-list reference"
        )
        let marker = try XCTUnwrap(configuration.body.range(of: "buildSettings = {"))
        let openingBrace = try XCTUnwrap(configuration.body[marker].lastIndex(of: "{"))
        return try balancedBlock(in: configuration.body, openingBrace: openingBrace)
    }

    private func pbxValue(for key: String, in source: String) throws -> String? {
        let escapedKey = NSRegularExpression.escapedPattern(for: key)
        let regex = try NSRegularExpression(
            pattern: "(?m)^[ \\t]*\(escapedKey) = ([^;\\n]+);$"
        )
        let matches = regex.matches(
            in: source,
            range: NSRange(source.startIndex..., in: source)
        )
        guard let match = matches.first else {
            return nil
        }
        XCTAssertEqual(matches.count, 1, "\(key) must be declared exactly once in its PBX block")
        let valueRange = try XCTUnwrap(Range(match.range(at: 1), in: source))
        return String(source[valueRange]).trimmingCharacters(in: .whitespaces)
    }

    private func balancedBlock(in source: String, openingBrace: String.Index) throws -> String {
        var depth = 0
        var index = openingBrace
        while index < source.endIndex {
            switch source[index] {
            case "{":
                depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    return String(source[openingBrace...index])
                }
            default:
                break
            }
            index = source.index(after: index)
        }
        throw ParsingError.unbalancedBraces
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

private struct LogoRendition: Hashable {
    let filename: String
    let idiom: String
    let scale: String
}

private struct PBXObject {
    let id: String
    let body: String
}

private enum ParsingError: Error {
    case unbalancedBraces
}

private final class XMLNode {
    let name: String
    let attributes: [String: String]
    var children: [XMLNode] = []

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    var descendants: [XMLNode] {
        children + children.flatMap(\.descendants)
    }

    func descendants(named name: String) -> [XMLNode] {
        descendants.filter { $0.name == name }
    }
}

private final class XMLTreeParserDelegate: NSObject, XMLParserDelegate {
    private var stack: [XMLNode] = []
    private(set) var root: XMLNode?

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let node = XMLNode(name: elementName, attributes: attributeDict)
        if let parent = stack.last {
            parent.children.append(node)
        } else {
            root = node
        }
        stack.append(node)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        stack.removeLast()
    }
}
