import 'dart:js_interop';
import 'dart:js_interop_unsafe';

bool printThermalReceiptHtml(String html) {
  try {
    final JSObject? doc = globalContext.getProperty<JSObject?>('document'.toJS);
    if (doc == null) return false;

    final JSObject? body = doc.getProperty<JSObject?>('body'.toJS);
    if (body == null) return false;

    final JSObject? existing = doc.callMethod<JSObject?>(
      'getElementById'.toJS,
      'renma-thermal-print-frame'.toJS,
    );
    existing?.callMethod<JSAny?>('remove'.toJS);

    final JSObject? iframe = doc.callMethod<JSObject?>(
      'createElement'.toJS,
      'iframe'.toJS,
    );
    if (iframe == null) return false;

    iframe.setProperty('id'.toJS, 'renma-thermal-print-frame'.toJS);
    final JSObject? style = iframe.getProperty<JSObject?>('style'.toJS);
    if (style != null) {
      style.setProperty('position'.toJS, 'fixed'.toJS);
      style.setProperty('right'.toJS, '0'.toJS);
      style.setProperty('bottom'.toJS, '0'.toJS);
      style.setProperty('width'.toJS, '0'.toJS);
      style.setProperty('height'.toJS, '0'.toJS);
      style.setProperty('border'.toJS, '0'.toJS);
      style.setProperty('visibility'.toJS, 'hidden'.toJS);
    }

    body.callMethod<JSAny?>('appendChild'.toJS, iframe);

    final JSObject? contentWin =
        iframe.getProperty<JSObject?>('contentWindow'.toJS);
    if (contentWin == null) return false;

    final JSObject? contentDoc =
        contentWin.getProperty<JSObject?>('document'.toJS);
    if (contentDoc == null) return false;

    contentDoc.callMethod<JSAny?>('open'.toJS);
    contentDoc.callMethod<JSAny?>('write'.toJS, html.toJS);
    contentDoc.callMethod<JSAny?>('close'.toJS);

    final JSFunction printCallback = (() {
      try {
        contentWin.callMethod<JSAny?>('focus'.toJS);
        contentWin.callMethod<JSAny?>('print'.toJS);
      } catch (_) {}
    }).toJS;

    globalContext.callMethod<JSAny?>(
      'setTimeout'.toJS,
      printCallback,
      120.toJS,
    );
    return true;
  } catch (_) {
    return false;
  }
}
