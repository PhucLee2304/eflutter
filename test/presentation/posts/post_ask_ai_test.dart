import 'package:dio/dio.dart';
import 'package:eflutter/data/models/post.dart';
import 'package:eflutter/data/repositories/post_repository.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/core/loading/loading_service.dart';
import 'package:eflutter/presentation/ai/ask_ai_selectable_text.dart';
import 'package:eflutter/presentation/posts/post_card.dart';
import 'package:eflutter/presentation/posts/post_comments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const author = PostUser(id: '1', name: 'Author', email: 'author@example.com');
const mentioned = PostUser(id: '2', name: 'Alice', email: 'alice@example.com');

PostItem post() => PostItem(
  id: 1,
  authorId: author.id,
  scope: 'PUBLIC',
  content: 'She ran into an old friend yesterday.',
  status: 'PUBLISHED',
  pinned: false,
  allowComments: false,
  likeCount: 0,
  commentCount: 1,
  liked: false,
  canEdit: false,
  canDelete: false,
  canPin: false,
  createdAt: DateTime(2026),
  author: author,
);

class FakePostRepository extends PostRepository {
  FakePostRepository() : super(Dio());

  @override
  Future<PostCommentPage> getComments(
    int postId, {
    int? parentId,
    int page = 1,
    int? pageSize,
  }) async => PostCommentPage(
    items: [
      PostCommentItem(
        id: 1,
        postId: postId,
        userId: author.id,
        content: 'She ran into an old friend yesterday.',
        likeCount: 0,
        liked: false,
        canEdit: false,
        canDelete: false,
        createdAt: DateTime(2026),
        user: author,
        replyToUser: mentioned,
      ),
    ],
    page: 1,
    pageCount: 1,
    total: 1,
  );
}

void main() {
  testWidgets('Ask AI appears only on full post content', (tester) async {
    final item = post();
    Widget card({required bool full, required bool enableAskAi}) => MaterialApp(
      home: Scaffold(
        body: PostCard(
          post: item,
          full: full,
          enableAskAi: enableAskAi,
          readOnly: false,
          onLike: () {},
          onPin: () {},
          onEdit: () {},
          onDelete: () {},
        ),
      ),
    );

    await tester.pumpWidget(card(full: false, enableAskAi: false));
    expect(find.byType(AskAiSelectableText), findsNothing);

    await tester.pumpWidget(card(full: true, enableAskAi: true));
    expect(find.byType(AskAiSelectableText), findsOneWidget);
    await tester.longPress(find.text(item.content));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsOneWidget);
  });

  testWidgets('Ask AI is limited to comment content', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    getIt.registerSingleton<LoadingService>(LoadingService());
    addTearDown(() => getIt.unregister<LoadingService>());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostComments(
            repo: FakePostRepository(),
            post: post(),
            readOnly: true,
            enableAskAi: true,
            focus: focus,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AskAiSelectableText), findsOneWidget);
    await tester.longPress(find.text('Author'));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsNothing);

    await tester.longPress(find.text('Alice '));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsNothing);

    await tester.longPress(find.byType(AskAiSelectableText));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsOneWidget);
  });
}
