import Foundation

/// Loads the vendored structured-field-tests suite from the bundle.
///
/// The suite is a set of top-level `*.json` files (parse cases) and a
/// `serialisation-tests/` folder (serialisation cases). Each file is a JSON
/// array of cases. See `SOURCE.md` for the upstream commit and license.
public enum ConformanceSuite {
    /// Every case in the vendored suite, in file order.
    public static func loadAll() throws -> [ConformanceCase] {
        guard let url = Bundle.module.url(forResource: "structured-field-tests", withExtension: nil) else {
            throw ConformanceError.missingResource
        }
        let fm = FileManager.default
        var contents: [String]
        do {
            contents = try fm.contentsOfDirectory(atPath: url.path)
        } catch {
            throw ConformanceError.cannotReadDirectory(error.localizedDescription)
        }
        var cases: [ConformanceCase] = []
        for name in contents.sorted() {
            let fileURL = url.appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: fileURL.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                // serialisation-tests/ and any other folder
                let sub = try loadDirectory(at: fileURL, filePrefix: name + "/")
                cases.append(contentsOf: sub)
            } else if name.hasSuffix(".json") {
                let loaded = try loadFile(at: fileURL, filePrefix: name)
                cases.append(contentsOf: loaded)
            }
        }
        return cases
    }

    private static func loadDirectory(at url: URL, filePrefix: String) throws -> [ConformanceCase] {
        let fm = FileManager.default
        var names: [String]
        do {
            names = try fm.contentsOfDirectory(atPath: url.path)
        } catch {
            throw ConformanceError.cannotReadDirectory(error.localizedDescription)
        }
        var cases: [ConformanceCase] = []
        for name in names.sorted() where name.hasSuffix(".json") {
            let fileURL = url.appendingPathComponent(name)
            let loaded = try loadFile(at: fileURL, filePrefix: filePrefix + name)
            cases.append(contentsOf: loaded)
        }
        return cases
    }

    private static func loadFile(at url: URL, filePrefix: String) throws -> [ConformanceCase] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ConformanceError.cannotReadFile(error.localizedDescription)
        }
        let decoded: [RawCase]
        do {
            decoded = try JSONDecoder().decode([RawCase].self, from: data)
        } catch {
            throw ConformanceError.cannotDecode(filePrefix, error.localizedDescription)
        }
        return decoded.map { $0.makeCase(file: filePrefix) }
    }

    /// Loads the expected-to-fail list: one `file::name` key per line.
    /// Blank lines and `#` comments are ignored.
    public static func loadExpectedToFail() throws -> Set<String> {
        guard let url = Bundle.module.url(forResource: "expected-to-fail", withExtension: "json") else {
            throw ConformanceError.missingExpectedToFail
        }
        let data = try Data(contentsOf: url)
        let keys: [String]
        do {
            keys = try JSONDecoder().decode([String].self, from: data)
        } catch {
            throw ConformanceError.cannotDecodeExpectedToFail(error.localizedDescription)
        }
        return Set(keys)
    }
}

public enum ConformanceError: Error, CustomStringConvertible {
    case missingResource
    case missingExpectedToFail
    case cannotReadDirectory(String)
    case cannotReadFile(String)
    case cannotDecode(String, String)
    case cannotDecodeExpectedToFail(String)

    public var description: String {
        switch self {
        case .missingResource: return "vendored suite not found in bundle"
        case .missingExpectedToFail: return "expected-to-fail.json not found in bundle"
        case .cannotReadDirectory(let m): return "cannot read directory: \(m)"
        case .cannotReadFile(let m): return "cannot read file: \(m)"
        case .cannotDecode(let f, let m): return "cannot decode \(f): \(m)"
        case .cannotDecodeExpectedToFail(let m): return "cannot decode expected-to-fail: \(m)"
        }
    }
}

/// The raw JSON shape of a single case, before interpretation.
private struct RawCase: Decodable {
    let name: String
    let raw: [String]?
    let header_type: HeaderType
    let expected: AnyJSON?
    let must_fail: Bool?
    let can_fail: Bool?
    let canonical: [String]?

    func makeCase(file: String) -> ConformanceCase {
        ConformanceCase(
            file: file,
            name: name,
            headerType: header_type,
            raw: raw,
            expected: expected.map { ConformanceValue.decode($0, headerType: header_type) } ?? .string("<no expected>"),
            mustFail: must_fail ?? false,
            canFail: can_fail ?? false,
            canonical: canonical
        )
    }
}
