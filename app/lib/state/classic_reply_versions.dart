import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Marks a subtree as rendering in strict Classic DeepSeek Mode so nested
/// message bubbles, thinking headers, and reply action rows align cleanly with
/// the official DeepSeek mobile UI without altering other modes.
class ClassicDeepSeekScope extends InheritedWidget {
  const ClassicDeepSeekScope({super.key, required this.enabled, required super.child});

  final bool enabled;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClassicDeepSeekScope>()?.enabled ?? false;

  @override
  bool updateShouldNotify(ClassicDeepSeekScope oldWidget) => oldWidget.enabled != enabled;
}

/// One recorded answer version for a regenerated reply (e.g. 1 / 2, 2 / 2).
@immutable
class ClassicReplyVersion {
  const ClassicReplyVersion({
    required this.text,
    this.reasoning = '',
    this.thinkingSeconds = 1,
  });

  final String text;
  final String reasoning;
  final int thinkingSeconds;
}

@immutable
class ClassicVersionHistory {
  const ClassicVersionHistory({required this.versions, required this.index});

  final List<ClassicReplyVersion> versions;
  final int index;

  int get count => versions.length;
  ClassicReplyVersion get current => versions[index.clamp(0, versions.length - 1)];
  bool get canPrev => index > 0;
  bool get canNext => index < versions.length - 1;

  ClassicVersionHistory copyWith({List<ClassicReplyVersion>? versions, int? index}) =>
      ClassicVersionHistory(versions: versions ?? this.versions, index: index ?? this.index);
}

class ClassicReplyVersionsNotifier extends Notifier<Map<String, ClassicVersionHistory>> {
  @override
  Map<String, ClassicVersionHistory> build() => const {};

  /// Records an initial + regenerated version pair or appends a new version.
  void recordVersion(
    String replyKey, {
    required ClassicReplyVersion previous,
    required ClassicReplyVersion next,
  }) {
    final existing = state[replyKey];
    if (existing == null) {
      state = {
        ...state,
        replyKey: ClassicVersionHistory(versions: [previous, next], index: 1),
      };
    } else {
      final list = [...existing.versions, next];
      state = {
        ...state,
        replyKey: ClassicVersionHistory(versions: list, index: list.length - 1),
      };
    }
  }

  /// Directly sets a pre-populated history (e.g. carried over after fork/regenerate or demo).
  void setHistory(String replyKey, ClassicVersionHistory history) {
    state = {...state, replyKey: history};
  }

  void selectIndex(String replyKey, int index) {
    final existing = state[replyKey];
    if (existing == null) return;
    final clamped = index.clamp(0, existing.versions.length - 1);
    if (clamped == existing.index) return;
    state = {...state, replyKey: existing.copyWith(index: clamped)};
  }

  void prev(String replyKey) {
    final existing = state[replyKey];
    if (existing == null || !existing.canPrev) return;
    selectIndex(replyKey, existing.index - 1);
  }

  void next(String replyKey) {
    final existing = state[replyKey];
    if (existing == null || !existing.canNext) return;
    selectIndex(replyKey, existing.index + 1);
  }
}

final classicReplyVersionsProvider =
    NotifierProvider<ClassicReplyVersionsNotifier, Map<String, ClassicReplyHistoryAlias>>(
      ClassicReplyVersionsNotifier.new,
    );

typedef ClassicReplyHistoryAlias = ClassicVersionHistory;

/// Controls whether Classic Mode automatically reads completed assistant replies aloud.
class ClassicAutoReadNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
  void set(bool value) => state = value;
}

final classicAutoReadProvider = NotifierProvider<ClassicAutoReadNotifier, bool>(ClassicAutoReadNotifier.new);
