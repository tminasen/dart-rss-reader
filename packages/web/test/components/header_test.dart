import 'package:jaspr_test/jaspr_test.dart';
import 'package:web_app/src/components/header.dart';

void main() {
  Finder buttonWithText(String label) =>
      find.ancestor(of: find.text(label), matching: find.tag('button'));

  group('Header', () {
    testComponents('should render app name when built', (tester) async {
      // Given: なし

      // When: Header を描画する
      tester.pumpComponent(Header(onRefresh: () {}));

      // Then: アプリ名が描画される
      expect(find.text('Dart RSS Reader'), findsOneComponent);
    });

    testComponents(
      'should call onRefresh once when refresh button is clicked',
      (tester) async {
        // Given: onRefresh の呼び出し回数を数える Header
        var count = 0;
        tester.pumpComponent(Header(onRefresh: () => count++));

        // When: 「更新」ボタンを押す
        await tester.click(buttonWithText('更新'));

        // Then: onRefresh が1回呼ばれ、アプリ名も描画される
        expect(count, equals(1));
        expect(find.text('Dart RSS Reader'), findsOneComponent);
      },
    );
  });
}
