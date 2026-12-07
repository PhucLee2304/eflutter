import 'package:dio/dio.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/data/data_sources/ai_remote_data.dart';
import 'package:eflutter/presentation/ai/ai_chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opens an old chat and sends follow-up with its ID', (
    tester,
  ) async {
    final sentBodies = <Map<String, dynamic>>[];
    final timestamp = DateTime.utc(2026, 12, 1).toIso8601String();
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            Object? data;
            if (options.method == 'GET' &&
                options.path == '/ai/api/v1/chat/conversations') {
              data = {
                'conversations': [
                  {
                    'id': 7,
                    'title': 'Present perfect',
                    'createdAt': timestamp,
                    'updatedAt': timestamp,
                  },
                ],
                'page': 1,
                'pageCounts': 1,
                'total': 1,
              };
            } else if (options.method == 'GET' &&
                options.path == '/ai/api/v1/chat/conversations/7') {
              data = {
                'conversation': {
                  'id': 7,
                  'title': 'Present perfect',
                  'createdAt': timestamp,
                  'updatedAt': timestamp,
                },
                'messages': [
                  {
                    'id': 1,
                    'role': 'user',
                    'content': 'What is present perfect?',
                    'createdAt': timestamp,
                  },
                  {
                    'id': 2,
                    'role': 'model',
                    'content': 'It connects past and present.',
                    'createdAt': timestamp,
                  },
                ],
                'page': 1,
                'pageCounts': 1,
                'total': 2,
              };
            } else if (options.method == 'POST' &&
                options.path == '/ai/api/v1/chat') {
              sentBodies.add(Map<String, dynamic>.from(options.data as Map));
              data = {
                'answer': 'I have finished my homework.',
                'conversationId': sentBodies.last['conversationId'] ?? 8,
              };
            } else {
              handler.reject(
                DioException(
                  requestOptions: options,
                  message:
                      'Unexpected request: ${options.method} ${options.path}',
                ),
              );
              return;
            }
            handler.resolve(
              Response(requestOptions: options, data: data, statusCode: 200),
            );
          },
        ),
      );
    getIt.registerSingleton<AiRemoteData>(AiRemoteData(dio));
    addTearDown(() => getIt.unregister<AiRemoteData>());

    await tester.pumpWidget(const MaterialApp(home: AiChatScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Chat history'));
    await tester.pumpAndSettle();
    expect(find.text('Present perfect'), findsOneWidget);
    await tester.tap(find.text('Present perfect'));
    await tester.pumpAndSettle();
    expect(find.text('What is present perfect?'), findsOneWidget);
    expect(find.textContaining('It connects past and present.'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'Give an example');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(sentBodies.last, {
      'message': 'Give an example',
      'conversationId': 7,
    });

    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'New question');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(sentBodies.last, {'message': 'New question'});
  });
}
