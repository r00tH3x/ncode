import 'package:flutter_test/flutter_test.dart';
import 'package:highlight/highlight_core.dart';
import 'package:ncode/core/jsx_highlight.dart';

void main() {
  test('mode JSX menyorot tag, atribut, ekspresi, dan kata kunci', () {
    final highlight = Highlight()
      ..registerLanguage('jsx', jsxHighlightMode)
      ..registerLanguage('tsx', tsxHighlightMode);

    final jsx = highlight
        .parse(
          'const el = <div className="app" onClick={() => setX(x + 1)}>'
          'Halo {name}</div>;',
          language: 'jsx',
        )
        .toHtml();

    expect(jsx, contains('hljs-tag'));
    expect(jsx, contains('hljs-attr'));
    expect(jsx, contains('className'));
    expect(jsx, contains('hljs-subst'));
    expect(jsx, contains('hljs-keyword'));

    final tsx = highlight
        .parse(
          'const el: JSX.Element = <MyComp value={1} />;',
          language: 'tsx',
        )
        .toHtml();

    expect(tsx, contains('hljs-tag'));
    expect(tsx, contains('MyComp'));
    expect(tsx, contains('hljs-attr'));
    expect(tsx, contains('hljs-subst'));
  });
}
