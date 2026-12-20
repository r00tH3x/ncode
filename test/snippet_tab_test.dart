import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/autocomplete/snippet_tab.dart';

void main() {
  test(r'$0 dihapus dan menjadi stop akhir', () {
    final parsed = parseSnippet('console.log(\$0);');
    expect(parsed.text, 'console.log();');
    expect(parsed.hasMarkers, isTrue);
    expect(parsed.stops, hasLength(1));
    expect(parsed.stops.single.order, 0);
    expect(parsed.stops.single.offset, 'console.log('.length);
    expect(parsed.stops.single.length, 0);
  });

  test('placeholder dan urutan tab 1,2,0', () {
    final parsed = parseSnippet(r'${1:name} = ${2:value};$0');
    expect(parsed.text, 'name = value;');
    expect(parsed.hasMarkers, isTrue);
    expect(parsed.stops.map((stop) => stop.order).toList(), <int>[1, 2, 0]);
    expect(parsed.stops[0].offset, 0);
    expect(parsed.stops[0].length, 4);
    expect(parsed.stops[0].placeholder, 'name');
    expect(parsed.stops[1].offset, 7);
    expect(parsed.stops[1].length, 5);
    expect(parsed.stops[2].offset, 13);
  });

  test('stop kosong dan stop akhir implisit', () {
    final parsed = parseSnippet('a\$1b');
    expect(parsed.text, 'ab');
    expect(parsed.stops.map((stop) => stop.order).toList(), <int>[1, 0]);
    expect(parsed.stops[0].offset, 1);
    expect(parsed.stops[1].offset, 2);
  });

  test('dolar yang di-escape menjadi literal dan tidak dianggap marker', () {
    final parsed = parseSnippet(r'harga \$1 dan \$0');
    expect(parsed.text, r'harga $1 dan $0');
    expect(parsed.hasMarkers, isFalse);
    expect(parsed.stops.single.offset, parsed.text.length);
  });

  test('snippet tanpa marker tetap bersih', () {
    final parsed = parseSnippet('display: flex;');
    expect(parsed.text, 'display: flex;');
    expect(parsed.hasMarkers, isFalse);
    expect(parsed.stops.single.offset, parsed.text.length);
  });

  test('placeholder dengan kurung kurawal isi tetap aman', () {
    final parsed = parseSnippet(r'ul { ${1:item} }$0');
    expect(parsed.text, 'ul { item }');
    expect(parsed.stops.first.offset, 5);
    expect(parsed.stops.first.length, 4);
  });
}
