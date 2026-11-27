import 'package:dio/dio.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/data/data_sources/ai_remote_data.dart';
import 'package:eflutter/presentation/ai/selected_text_ai_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('transcript sheet sends the entire segment to its own API', (
    tester,
  ) async {
    const segment = 'Wait, what happened? She ran into an old friend!';
    String? path;
    Object? requestBody;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            path = options.path;
            requestBody = options.data;
            handler.resolve(
              Response(
                requestOptions: options,
                data: {'answer': 'Nghĩa của cả đoạn.'},
                statusCode: 200,
              ),
            );
          },
        ),
      );
    getIt.registerSingleton<AiRemoteData>(AiRemoteData(dio));
    addTearDown(() => getIt.unregister<AiRemoteData>());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  SelectedTextAiSheet.showTranscript(context, segment),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(path, '/ai/api/v1/transcripts/explain');
    expect(requestBody, {'content': segment});
    expect(find.text('Transcript'), findsOneWidget);
    expect(find.text('Nghĩa của cả đoạn.'), findsOneWidget);
  });
}
