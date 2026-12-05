import AppKit
import SwiftTerm

/// Stands in for the terminal's `terminalDelegate` for one reason: OSC 52 clipboard reads are
/// denied, so no program running in the terminal, local or remote, can read the clipboard.
///
/// Every other requirement of `TerminalViewDelegate` (all 22, at SwiftTerm 1.99.5) is forwarded
/// to the `LocalProcessTerminalView`, which is what it would have received itself. Writes
/// (`clipboardCopy`, OSC 52) are forwarded too. Re-check the protocol at every SwiftTerm bump:
/// a requirement added with a default implementation, and not listed here, would skip the
/// view's own one.
///
/// The view holds its delegate weakly, so the owner keeps this object alive.
@MainActor
final class ClipboardReadGuard: TerminalViewDelegate {
  private weak var view: LocalProcessTerminalView?

  init(view: LocalProcessTerminalView) {
    self.view = view
  }

  // MARK: The one denial

  /// OSC 52 read: always denied, whatever the clipboard holds.
  func clipboardRead(source: TerminalView) -> Data? { nil }

  // MARK: Forwarded to the view

  func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
    view?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
  }

  func setTerminalTitle(source: TerminalView, title: String) {
    view?.setTerminalTitle(source: source, title: title)
  }

  func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
    view?.hostCurrentDirectoryUpdate(source: source, directory: directory)
  }

  func send(source: TerminalView, data: ArraySlice<UInt8>) {
    view?.send(source: source, data: data)
  }

  func scrolled(source: TerminalView, position: Double) {
    view?.scrolled(source: source, position: position)
  }

  func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
    view?.requestOpenLink(source: source, request: request)
  }

  @available(*, deprecated, message: "Forwards the deprecated requirement of the protocol")
  func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
    view?.requestOpenLink(source: source, link: link, params: params)
  }

  func bell(source: TerminalView) {
    view?.bell(source: source)
  }

  func bell(source: TerminalView, style: BellStyle) {
    view?.bell(source: source, style: style)
  }

  func clipboardCopy(source: TerminalView, content: Data) {
    view?.clipboardCopy(source: source, content: content)
  }

  func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities {
    view?.kittyClipboardCapabilities(source: source) ?? []
  }

  func kittyClipboardAvailableMimeTypes(
    source: TerminalView, location: KittyClipboardLocation
  ) -> [String]? {
    view?.kittyClipboardAvailableMimeTypes(source: source, location: location)
  }

  func kittyClipboardRead(
    source: TerminalView, location: KittyClipboardLocation, mimeType: String
  ) -> KittyClipboardReadResult? {
    view?.kittyClipboardRead(source: source, location: location, mimeType: mimeType)
  }

  func kittyClipboardWrite(
    source: TerminalView, location: KittyClipboardLocation, content: KittyClipboardWriteContent
  ) -> KittyClipboardWriteResult {
    view?.kittyClipboardWrite(source: source, location: location, content: content)
      ?? .unsupported
  }

  func kittyClipboardRequestPermission(
    source: TerminalView, request: KittyClipboardPermissionRequest
  ) -> KittyClipboardPermissionResult {
    view?.kittyClipboardRequestPermission(source: source, request: request) ?? .deny
  }

  func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
    view?.iTermContent(source: source, content: content)
  }

  func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
    view?.rangeChanged(source: source, startY: startY, endY: endY)
  }

  func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
    view?.programStatusChanged(source: source, records: records)
  }

  func selectionFinished(source: TerminalView) {
    view?.selectionFinished(source: source)
  }

  func progressReport(source: TerminalView, report: Terminal.ProgressReport) {
    view?.progressReport(source: source, report: report)
  }

  func notification(source: TerminalView, title: String, body: String) {
    view?.notification(source: source, title: title, body: body)
  }
}
