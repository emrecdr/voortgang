import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // A floor, because there was none. The window could be dragged down to a
    // strip, and the dashboard's own accessibility tests already establish
    // that 320 logical pixels is the narrowest width its layout was designed
    // and measured against — below that it is not degrading, it is simply
    // being asked to do something nobody checked.
    //
    // 480 x 600 rather than 320: the two-column layout starts at 840
    // (`wideLayoutWidth`), so this is comfortably a single column with room
    // for the header's three blocks stacked, which is the smallest shape the
    // screen is actually meant to take on a desktop.
    self.contentMinSize = NSSize(width: 480, height: 600)

    // Wide enough for the two-column layout, which the template's own size is
    // not. Only until there is a size to come back to: the order matters,
    // because naming the window first would save this one over it.
    let name = "MainWindow"
    if !self.setFrameUsingName(name) {
      self.setContentSize(NSSize(width: 1100, height: 800))
      self.center()
    }
    self.setFrameAutosaveName(name)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
