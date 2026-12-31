import Foundation
import WebKit

/// Track unsaved input so Moon can keep an edited page awake.
/// No field values cross this bridge, including for subframes or shadow roots.
final class MoonDraftRelay: NSObject, WKScriptMessageHandler {
    static let name = "moonDirty"
    weak var tab: Tab?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let id = body["id"] as? String,
              UUID(uuidString: id) != nil, let dirty = body["dirty"] as? Bool else { return }
        MainActor.assumeIsolated {
            guard let tab else { return }
            if dirty {
                if tab.moonDirtyFrames.count >= 256 { tab.moonDirtyOverflow = true }
                else { tab.moonDirtyFrames.insert(id) }
            } else { tab.moonDirtyFrames.remove(id) }
        }
    }
    static let script = """
    (() => {
      const id = crypto.randomUUID(); let dirty = false;
      const publish = () => window.webkit.messageHandlers.moonDirty.postMessage({id, dirty});
      window.__moonMarkDirty = () => { dirty = true; publish(); };
      document.addEventListener('input', e => { if(e.isTrusted) window.__moonMarkDirty(); }, true);
      window.addEventListener('pageshow', publish);
    })();
    """
}
