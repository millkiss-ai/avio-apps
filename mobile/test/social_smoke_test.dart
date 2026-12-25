import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/widgets/social_widgets.dart';

Map<String, dynamic> _samplePost({
  String? text = 'Sunset over the ridge tonight #pulse #trail',
  String audience = 'FOLLOWERS',
  List<Map<String, dynamic>> media = const [],
}) {
  return {
    'id': 'post-1',
    'authorId': 'user-1',
    'text': text,
    'audience': audience,
    'audienceLabel': audience == 'FOLLOWERS'
        ? 'Followers'
        : audience == 'PRIVATE'
            ? 'Only me'
            : 'Everyone',
    'hashtags': ['pulse', 'trail'],
    'media': media,
    'createdAt': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
    'author': {
      'id': 'user-1',
      'username': 'maya',
      'displayName': 'Maya Chen',
      'avatarUrl': null,
      'isVerified': true,
      'rank': 4,
      'rankTier': 'Gold',
      'isOnline': true,
    },
    'likeCount': 3,
    'commentCount': 2,
    'shareCount': 1,
    'saveCount': 0,
    'likedByViewer': false,
    'savedByViewer': false,
    'isOwnPost': false,
    'isFollowingAuthor': true,
  };
}

Widget _wrap(Widget child) {
  return ChangeNotifierProvider<PulseApi>.value(
    value: PulseApi(),
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('SocialPostCard renders author, text, hashtags and counts', (tester) async {
    String? tappedAuthor;
    String? tappedTag;
    await tester.pumpWidget(
      _wrap(
        SocialPostCard(
          post: _samplePost(),
          onAuthorTap: (value) => tappedAuthor = value,
          onTagTap: (value) => tappedTag = value,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);

    expect(find.text('Maya Chen'), findsOneWidget);
    expect(find.text('@maya'), findsOneWidget);
    expect(find.textContaining('Sunset over the ridge tonight'), findsOneWidget);
    expect(find.text('Followers'), findsOneWidget);
    expect(find.text('#pulse'), findsOneWidget);
    expect(find.text('#trail'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('· 2h'), findsOneWidget);

    await tester.tap(find.text('#pulse'));
    await tester.pump();
    expect(tappedTag, 'pulse');

    await tester.tap(find.text('Maya Chen'));
    await tester.pump();
    expect(tappedAuthor, 'maya');
  });

  testWidgets('SocialPostCard keeps video media as an honest placeholder', (tester) async {
    await tester.pumpWidget(
      _wrap(
        SocialPostCard(
          post: _samplePost(
            text: 'Clip from the trail',
            audience: 'PUBLIC',
            media: [
              {
                'id': 'media-1',
                'type': 'VIDEO',
                'url': 'data:video/mp4;base64,AAAA',
                'caption': 'Ridge walk at dusk',
              },
            ],
          ),
          onChanged: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('Video'), findsOneWidget);
    expect(find.text('Ridge walk at dusk'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_outline_rounded), findsOneWidget);
    // Public posts don't show an audience pill.
    expect(find.text('Everyone'), findsNothing);
  });

  testWidgets('SocialPostCard does not offer reporting your own post', (tester) async {
    final own = _samplePost(text: 'My own update')
      ..['isOwnPost'] = true;
    await tester.pumpWidget(_wrap(SocialPostCard(post: own)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Share post'), findsOneWidget);
    expect(find.text('Report post'), findsNothing);
  });
}
