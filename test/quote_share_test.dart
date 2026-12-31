import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/quote_share.dart';

void main() {
  const author = AssetImage('assets/resoner/Gandhi.png');

  testWidgets('첫 프레임에 바로 캡처해도 아이콘과 저자 사진이 빠지지 않는다', (tester) async {
    final directory = Directory.systemTemp.createTempSync('quote_share_test');
    addTearDown(() => directory.deleteSync(recursive: true));
    Uint8List? shared;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => directory.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async {
        final paths = (call.arguments as Map)['paths'] as List;
        shared = File(paths.single as String).readAsBytesSync();
        return 'com.example/share';
      },
    );

    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (value) {
              context = value;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    var sharedCount = 0;
    await tester.runAsync(() async {
      var isDone = false;
      final sharing = QuoteShare.shareAsImage(
        context: context,
        author: '마하트마 간디',
        content: '명언 본문',
        authorImage: author,
        onShared: () async => sharedCount++,
      ).whenComplete(() => isDone = true);
      for (var i = 0; i < 300 && !isDone; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
      await sharing;
    });
    expect(shared, isNotNull);
    expect(sharedCount, 1);

    // 이미지가 모두 준비된 상태에서 넉넉히 기다려 그린 카드와 같아야 한다.
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          type: MaterialType.transparency,
          child: Align(
            alignment: Alignment.topLeft,
            child: SingleChildScrollView(
              child: RepaintBoundary(
                key: key,
                child: const QuoteShareCard(
                  author: '마하트마 간디',
                  content: '명언 본문',
                  authorImage: author,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final expected = await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List();
    });
    expect(listEquals(shared, expected), isTrue);
  });
}
