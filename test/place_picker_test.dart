import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/dong.dart';
import 'package:nagado/data/places.dart';
import 'package:nagado/screens/place_picker.dart';

void main() {
  testWidgets('시도 → 시군구 → 동으로 전국 동을 고른다', (tester) async {
    await tester.runAsync(() => DongIndex.load()); // 1.7MB 경계 데이터를 미리 읽어 둔다
    Place? picked;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => TextButton(onPressed: () async => picked = await pickPlace(context), child: const Text('열기'))),
    ));
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // FutureBuilder 가 받게
    await tester.pump(const Duration(seconds: 1));
    for (final label in ['강원특별자치도', '강릉시', '교2동']) {
      await tester.tap(find.text(label));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(picked?.name, '교2동');
    expect(picked?.area, '강원특별자치도 강릉시');
    expect(picked?.code, startsWith('51150'));
    expect(picked?.isCurrent, isFalse);
  });
}
