import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ActivityStatus {
  running,
  completed,
  error,
}

class ActivityTask {
  final String id;
  final String title;
  final String description;
  final ActivityStatus status;
  final DateTime startedAt;
  final DateTime? completedAt;
  final String? error;

  const ActivityTask({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.startedAt,
    this.completedAt,
    this.error,
  });

  Duration get duration => (completedAt ?? DateTime.now()).difference(startedAt);

  bool get isRunning => status == ActivityStatus.running;

  ActivityTask copyWith({
    String? title,
    String? description,
    ActivityStatus? status,
    DateTime? completedAt,
    String? error,
  }) {
    return ActivityTask(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      startedAt: startedAt,
      completedAt: completedAt ?? this.completedAt,
      error: error ?? this.error,
    );
  }
}

class ActivityNotifier extends StateNotifier<List<ActivityTask>> {
  static const int _maxHistory = 25;

  ActivityNotifier() : super(const []);

  void startTask(
    String id, {
    required String title,
    required String description,
  }) {
    final now = DateTime.now();
    final existingIndex = state.indexWhere((t) => t.id == id);

    if (existingIndex >= 0) {
      final updated = List<ActivityTask>.from(state);
      updated[existingIndex] = ActivityTask(
        id: id,
        title: title,
        description: description,
        status: ActivityStatus.running,
        startedAt: now,
      );
      state = updated;
    } else {
      final newTask = ActivityTask(
        id: id,
        title: title,
        description: description,
        status: ActivityStatus.running,
        startedAt: now,
      );
      state = [newTask, ...state].take(_maxHistory).toList();
    }
  }

  void updateTask(
    String id, {
    String? title,
    required String description,
  }) {
    final index = state.indexWhere((t) => t.id == id);
    if (index < 0) return;

    final updated = List<ActivityTask>.from(state);
    updated[index] = updated[index].copyWith(
      title: title,
      description: description,
    );
    state = updated;
  }

  void completeTask(
    String id, {
    String? description,
  }) {
    final index = state.indexWhere((t) => t.id == id);
    if (index < 0) return;

    final updated = List<ActivityTask>.from(state);
    final task = updated[index];
    updated[index] = task.copyWith(
      description: description ?? task.description,
      status: ActivityStatus.completed,
      completedAt: DateTime.now(),
    );
    state = updated;
  }

  void failTask(
    String id, {
    required String error,
    String? description,
  }) {
    final index = state.indexWhere((t) => t.id == id);
    if (index < 0) return;

    final updated = List<ActivityTask>.from(state);
    final task = updated[index];
    updated[index] = task.copyWith(
      description: description ?? task.description,
      status: ActivityStatus.error,
      completedAt: DateTime.now(),
      error: error,
    );
    state = updated;
  }

  void clearHistory() {
    state = state.where((t) => t.isRunning).toList();
  }
}

final activityProvider = StateNotifierProvider<ActivityNotifier, List<ActivityTask>>((ref) {
  return ActivityNotifier();
});

final activeTasksProvider = Provider<List<ActivityTask>>((ref) {
  final tasks = ref.watch(activityProvider);
  return tasks.where((t) => t.isRunning).toList();
});

final hasActiveTasksProvider = Provider<bool>((ref) {
  final activeTasks = ref.watch(activeTasksProvider);
  return activeTasks.isNotEmpty;
});

final latestActiveTaskProvider = Provider<ActivityTask?>((ref) {
  final activeTasks = ref.watch(activeTasksProvider);
  return activeTasks.isNotEmpty ? activeTasks.first : null;
});
