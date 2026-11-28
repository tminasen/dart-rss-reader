import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../theme.dart';

class Header extends StatelessComponent {
  const Header({required this.onRefresh, super.key});

  /// 「更新」ボタンが押されたときに呼ばれる。
  final VoidCallback onRefresh;

  @override
  Component build(BuildContext context) {
    return header(
      styles: const Styles(
        display: Display.flex,
        alignItems: AlignItems.center,
        justifyContent: JustifyContent.spaceBetween,
        backgroundColor: bgWhite,
        border: Border.only(
          bottom: BorderSide.solid(color: borderBlack, width: Unit.pixels(1)),
        ),
        padding: Padding.symmetric(
          vertical: Unit.pixels(16),
          horizontal: Unit.pixels(32),
        ),
      ),
      [
        h1(
          styles: const Styles(
            margin: Margin.zero,
            fontSize: Unit.pixels(18),
            fontWeight: FontWeight.bold,
            color: textBlack,
          ),
          [Component.text('Dart RSS Reader')],
        ),
        button(
          type: ButtonType.button,
          onClick: onRefresh,
          styles: const Styles(
            backgroundColor: bgWhite,
            border: Border.all(color: borderBlack, width: Unit.pixels(1)),
            radius: BorderRadius.circular(Unit.pixels(6)),
            padding: Padding.symmetric(
              vertical: Unit.pixels(8),
              horizontal: Unit.pixels(14),
            ),
            fontSize: Unit.pixels(13),
            fontWeight: FontWeight.w500,
            color: textBlack,
            lineHeight: lineHeightBase,
            whiteSpace: WhiteSpace.noWrap,
            cursor: Cursor.pointer,
            fontFamily: notoSansJp,
          ),
          [Component.text('更新')],
        ),
      ],
    );
  }
}
