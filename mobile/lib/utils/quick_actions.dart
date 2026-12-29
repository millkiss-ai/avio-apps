import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../screens/chat_thread_screen.dart';

/// Starts (or reopens) a 1:1 conversation, sends a real "Hi 👋" message and
/// opens the chat thread. Nothing is faked: if the API rejects the action the
/// server error is shown in a snack bar and the thread is not opened with a
/// pretend message.
///
/// Incoming message requests cannot be replied to until accepted, so in that
/// case the thread opens with the request banner instead of claiming a message
/// was delivered.
Future<void> sayHiToUser(BuildContext context, Map<String, dynamic> user) async {
  final api = context.read<PulseApi>();
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final userId = user['id'] as String?;
  if (userId == null || userId.isEmpty) return;
  final name = ((user['profile'] is Map ? (user['profile'] as Map)['displayName'] : null) as String?) ??
      (user['username'] as String?) ??
      'them';
  try {
    final conversation = await api.startConversation(userId);
    final conversationId = conversation['id'] as String?;
    final myId = api.currentUser?['id'];
    final pendingIncoming = conversation['requestStatus'] == 'PENDING' &&
        conversation['requestedById'] != null &&
        conversation['requestedById'] != myId;
    var sent = false;
    if (conversationId != null && conversationId.isNotEmpty && !pendingIncoming) {
      await api.sendChatMessage(conversationId, {'text': 'Hi 👋'});
      sent = true;
    }
    if (!navigator.mounted) return;
    if (sent) {
      messenger.showSnackBar(SnackBar(content: Text('You said hi to $name')));
    }
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(conversation: conversation)),
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(pulseErrorMessage(error, fallback: 'Could not say hi right now.'))),
    );
  }
}
