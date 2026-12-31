import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoLocalizations, DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Os textos que o próprio Flutter escreve (o menu do campo de texto, a volta
/// lida em voz alta), em português. O app não tem outro idioma.
class SystemTexts extends DefaultCupertinoLocalizations {
  const SystemTexts();

  static const delegate = _SystemTextsDelegate();

  @override
  String get cutButtonLabel => 'Recortar';

  @override
  String get copyButtonLabel => 'Copiar';

  @override
  String get pasteButtonLabel => 'Colar';

  @override
  String get selectAllButtonLabel => 'Selecionar tudo';

  @override
  String get clearButtonLabel => 'Limpar';

  @override
  String get backButtonLabel => 'Voltar';

  @override
  String get modalBarrierDismissLabel => 'Fechar';
}

class _SystemTextsDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const _SystemTextsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'pt';

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture(const SystemTexts());

  @override
  bool shouldReload(_SystemTextsDelegate old) => false;
}
