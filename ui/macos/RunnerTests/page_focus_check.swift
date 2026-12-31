// Confere o PageFocus com uma WKWebView de verdade, numa janela que nunca vai à
// tela. Quem o compila e roda é test/core/page_focus_native_test.dart.
import Cocoa
import WebKit

/// Como o WebKit: toma o atalho, e só o recusa quando ele mesmo o devolve.
final class StubPage: WKWebView {
  var returning = false
  var asked = 0

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    asked += 1
    return !returning
  }
}

@main
struct PageFocusCheck {
  static func main() {
    _ = NSApplication.shared
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 200), styleMask: [.borderless],
      backing: .buffered, defer: true)
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    let composer = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
    let page = WKWebView(frame: NSRect(x: 200, y: 0, width: 200, height: 200))
    root.addSubview(composer)
    root.addSubview(page)
    window.contentView = root

    func click(_ x: CGFloat) -> NSEvent {
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: NSPoint(x: x, y: 100), modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func check(_ ok: Bool, _ what: String) {
      if !ok {
        print("falhou: \(what)")
        exit(1)
      }
    }

    let focus = PageFocus()
    check(PageFocus.page(of: page) === page, "a página é achada")
    check(PageFocus.page(of: composer) == nil, "o campo não é página")
    check(focus.allows(composer, over: root), "sem página em foco nada muda")

    focus.saw(click(300), in: window)
    check(!focus.allows(composer, over: page), "clicada, a página fica com o teclado")
    check(focus.allows(nil, over: page), "a janela pode soltar o foco")
    focus.saw(click(100), in: window)
    check(focus.allows(composer, over: page), "o clique fora devolve o teclado")

    focus.saw(click(300), in: window)
    focus.release()
    check(focus.allows(composer, over: page), "um item de menu pode tomar o teclado")
    window.makeFirstResponder(page)
    focus.returned(to: window)
    check(!focus.allows(composer, over: page), "na volta de outro app ele é da página")

    func key(
      _ code: UInt16, at time: TimeInterval, _ flags: NSEvent.ModifierFlags = .command
    ) -> NSEvent {
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: time,
        windowNumber: 0, context: nil, characters: "j", charactersIgnoringModifiers: "j",
        isARepeat: false, keyCode: code)!
    }
    let stub = StubPage(frame: .zero)
    let shortcut = key(38, at: 1)
    focus.saw(click(300), in: window)
    check(focus.perform(shortcut, on: stub), "o atalho é da página primeiro")
    check(!focus.allows(composer, over: page), "o atalho que a página usa não tira o teclado dela")
    stub.returning = true
    check(!focus.perform(shortcut, on: stub), "o que ela não quer segue ao menu e à Flutter")
    check(focus.allows(composer, over: page), "o que o atalho abrir pode tomar o teclado")
    stub.returning = false
    check(!focus.perform(shortcut, on: stub), "devolvido pela Flutter, não volta à página")
    check(stub.asked == 2, "a página não o vê de novo")
    check(focus.perform(key(38, at: 2), on: stub), "o próximo aperto é outro atalho")

    // O ⌃` não passa por performKeyEquivalent: a página o recebe como tecla, e o
    // WebKit devolve à janela o que ela não quis.
    focus.saw(click(300), in: window)
    window.makeFirstResponder(page)
    focus.saw(key(50, at: 3, .control), in: window)
    check(!focus.allows(composer, over: page), "o ⌃ vai primeiro à página")
    focus.saw(key(50, at: 3, .control), in: window)
    check(focus.allows(composer, over: page), "devolvido, o que ele abrir pode tomar o teclado")
    focus.saw(click(300), in: window)
    focus.saw(key(26, at: 4, []), in: window)
    focus.saw(key(26, at: 4, []), in: window)
    check(!focus.allows(composer, over: page), "uma letra devolvida não tira o teclado da página")
    print("ok")
  }
}
