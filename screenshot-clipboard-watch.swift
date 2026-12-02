// Fast screenshot clipboard watcher for mac-screenshot-touchbar.
//
// Watches the screenshot folder with a DispatchSource and puts the newest image
// on the clipboard as soon as the capture finishes writing it, usually within a
// tenth of a second. The shell script in this repo does the same job through
// launchd folder events, a second or so slower, and stays as the fallback when
// no Swift compiler is available.
import AppKit
import Foundation

let arguments = CommandLine.arguments
if arguments.count < 3 {
  FileHandle.standardError.write(Data("usage: screenshot-clipboard-watch <folder> <state>\n".utf8))
  exit(2)
}

let folder = URL(fileURLWithPath: arguments[1])
let stateURL = URL(fileURLWithPath: arguments[2])
let stateDir = stateURL.deletingLastPathComponent()
try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)

struct Shot {
  let mtime: Int
  let name: String
  let url: URL
}

func isImage(_ url: URL) -> Bool {
  switch url.pathExtension.lowercased() {
  case "png", "jpg", "jpeg": return true
  default: return false
  }
}

func screenshots() -> [Shot] {
  let keys: [URLResourceKey] = [.contentModificationDateKey]
  guard let items = try? FileManager.default.contentsOfDirectory(
    at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
  ) else { return [] }

  var shots: [Shot] = []
  for url in items where isImage(url) {
    let modified = (try? url.resourceValues(forKeys: Set(keys)))?.contentModificationDate ?? .distantPast
    shots.append(Shot(mtime: Int(modified.timeIntervalSince1970), name: url.lastPathComponent, url: url))
  }
  return shots
}

func readState() -> (Int, String) {
  guard let text = try? String(contentsOf: stateURL, encoding: .utf8) else { return (0, "") }
  let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
  let mtime = parts.first.flatMap { Int($0) } ?? 0
  let name = parts.count > 1 ? String(parts[1]) : ""
  return (mtime, name)
}

func writeState(_ shot: Shot) {
  let text = "\(shot.mtime)\t\(shot.name)\n"
  try? text.write(to: stateURL, atomically: true, encoding: .utf8)
}

// The capture writes the file in pieces. Wait until its size stops moving so the
// clipboard never gets a half written PNG.
func waitUntilStable(_ url: URL) -> Bool {
  var previous = -1
  for _ in 0..<20 {
    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? -1
    if size > 0 && size == previous { return true }
    previous = size
    usleep(20_000)
  }
  return previous > 0
}

func copy(_ shot: Shot) -> Bool {
  guard waitUntilStable(shot.url) else { return false }
  guard let data = try? Data(contentsOf: shot.url) else { return false }

  let pasteboard = NSPasteboard.general
  pasteboard.clearContents()
  let pngOK = pasteboard.setData(data, forType: .png)
  // Also expose the file itself, so terminals and editors that look for a file
  // reference can attach the screenshot instead of ignoring the image.
  pasteboard.setString(shot.url.absoluteString, forType: .fileURL)
  pasteboard.setString(shot.url.path, forType: .string)
  return pngOK
}

let queue = DispatchQueue(label: "screenshot-clipboard")
var busy = false
var again = false

func processNew() {
  if busy {
    again = true
    return
  }
  busy = true

  let (lastMtime, lastName) = readState()
  let pending = screenshots().filter { shot in
    shot.mtime > lastMtime || (shot.mtime == lastMtime && shot.name > lastName)
  }
  let newest = pending.max { left, right in
    left.mtime == right.mtime ? left.name < right.name : left.mtime < right.mtime
  }

  if let shot = newest, copy(shot) {
    writeState(shot)
  }

  busy = false
  if again {
    again = false
    queue.asyncAfter(deadline: .now() + 0.05, execute: processNew)
  }
}

// First run only records the clock, so screenshots taken before the watcher was
// installed are never pushed into the clipboard.
if !FileManager.default.fileExists(atPath: stateURL.path) {
  let stamp = "\(Int(Date().timeIntervalSince1970))\t\n"
  try? stamp.write(to: stateURL, atomically: true, encoding: .utf8)
}

let descriptor = open(folder.path, O_EVTONLY)
if descriptor < 0 {
  FileHandle.standardError.write(Data("cannot watch \(folder.path)\n".utf8))
  exit(1)
}

let source = DispatchSource.makeFileSystemObjectSource(
  fileDescriptor: descriptor,
  eventMask: [.write, .extend, .rename, .delete],
  queue: queue
)

source.setEventHandler {
  // Give the capture a moment to create or finish the file, then handle it once.
  queue.asyncAfter(deadline: .now() + 0.08, execute: processNew)
}

source.setCancelHandler {
  close(descriptor)
}

source.resume()
dispatchMain()
