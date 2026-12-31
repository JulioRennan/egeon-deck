import Cocoa
import WebKit

/// Quem fica com o teclado entre a Flutter e a página web da mesma janela.
///
/// O motor da Flutter não sabe que a página tem o foco. Na volta de outro app
/// ele restaura o dele e chama `makeFirstResponder` por cima da página: a
/// seleção dela some e o que se digita cai no composer. E o plugin de texto,
/// que continua na janela enquanto um campo da Flutter tem o foco, atende o ⌘C
/// e o ⌘V antes da página. Aqui a página clicada fica com o teclado até um
/// gesto de quem usa tirá-lo dela.
final class PageFocus {
  /// Um gesto fora da página (clique, atalho, item de menu) liberou o foco.
  private var released = true

  /// A página de que `responder` faz parte, se faz.
  static func page(of responder: NSResponder?) -> WKWebView? {
    var view = responder as? NSView
    while let current = view {
      if let page = current as? WKWebView { return page }
      view = current.superview
    }
    return nil
  }

  /// Um evento chegou à janela, antes de ela o entregar.
  func saw(_ event: NSEvent, in window: NSWindow) {
    switch event.type {
    case .leftMouseDown, .rightMouseDown, .otherMouseDown:
      let root = window.contentView?.superview ?? window.contentView
      let hit = root?.hitTest(root?.convert(event.locationInWindow, from: nil) ?? .zero)
      released = Self.page(of: hit) == nil
    case .keyDown:
      // O atalho com ⌃ chega à página como tecla comum, e o WebKit manda de volta
      // à janela o que ela não quis. Só atalho: a letra devolvida não abre nada.
      guard !event.modifierFlags.isDisjoint(with: [.control, .command]),
        Self.page(of: window.firstResponder) != nil
      else { return }
      if let sent, sent == (event.timestamp, event.keyCode) { release() }
      sent = (event.timestamp, event.keyCode)
    default:
      break
    }
  }

  /// Um atalho ou um item de menu pode abrir algo que precisa do teclado (a
  /// paleta, um diálogo).
  func release() { released = true }

  /// Voltou-se à janela: o motor vai restaurar o foco dele.
  func returned(to window: NSWindow) {
    if Self.page(of: window.firstResponder) != nil { released = false }
  }

  /// O último atalho que a janela entregou à página como tecla.
  private var sent: (at: TimeInterval, key: UInt16)?

  /// O último atalho que a página recusou.
  private var refused: (at: TimeInterval, key: UInt16)?

  /// Entrega o atalho à página em foco. O que ela recusa volta por aqui duas
  /// vezes: do WebKit, para o menu e a Flutter o verem, e da Flutter, se ela
  /// também não o quiser. Na segunda a página o tomaria de novo, sem fim.
  func perform(_ event: NSEvent, on page: WKWebView) -> Bool {
    if let refused, refused == (event.timestamp, event.keyCode) { return false }
    if page.performKeyEquivalent(with: event) { return true }
    refused = (event.timestamp, event.keyCode)
    release()
    return false
  }

  /// Se `next` pode tomar o lugar de `current`.
  func allows(_ next: NSResponder?, over current: NSResponder?) -> Bool {
    guard !released, let page = Self.page(of: current), page.window != nil,
      let view = next as? NSView
    else { return true }
    return Self.page(of: view) != nil
  }
}
