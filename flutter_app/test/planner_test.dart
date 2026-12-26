import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/planner.dart';

void main() {
  group('state parsing and ordering', () {
    test('loads the AppState JSON shape and normalizes incomplete values', () {
      final state = AppState.parse('''
        {"projects":[{"id":"p","name":"Planner"}],
         "versions":[{"id":"v","projectId":"p","name":"v1","status":"active"}],
         "tasks":[{"id":"t","projectId":"p","versionId":"v","title":"One"}],
         "history":[],"theme":"dark"}
      ''');
      expect(state.projects, hasLength(1));
      expect(state.versions, hasLength(1));
      expect(state.tasks, hasLength(1));
      expect(state.tasks.single.priority, 'normal');
      expect(state.tasks.single.due, '');
      expect(state.theme, 'dark');
    });

    test('bad JSON returns a valid empty state', () {
      final state = AppState.parse('{not JSON');
      expect(state.projects, isEmpty);
      expect(state.versions, isEmpty);
      expect(state.tasks, isEmpty);
      expect(state.history, isEmpty);
      expect(state.theme, 'light');
    });

    test('activation demotes previous active and sorts new active first', () {
      final state = AppState();
      final project = Project('p', 'Planner', '', 'active', '2026-01-01');
      final old = Version(
        'old',
        'p',
        'v1',
        '',
        '',
        'active',
        '2026-01-01',
        null,
      );
      final next = Version(
        'next',
        'p',
        'v2',
        '',
        '',
        'planned',
        '2026-01-02',
        null,
      );
      state.projects.add(project);
      state.versions.addAll([old, next]);
      activateVersion(state, project, next);
      expect(old.status, 'planned');
      expect(next.status, 'active');
      expect(orderedVersions(state, 'p').first.id, 'next');
      expect(state.history.single.text, 'Made v2 active');
    });
  });

  group('ship choices', () {
    late AppState state;
    late Project project;
    late Version current;
    late Version next;
    late Task open;
    late Task done;

    setUp(() {
      state = AppState();
      project = Project('p', 'Planner', '', 'active', '2026-01-01');
      current = Version(
        'v1',
        'p',
        'v1',
        '',
        '2026-12-30',
        'active',
        '2026-01-01',
        null,
      );
      next = Version(
        'v2',
        'p',
        'v2',
        '',
        '2027-01-15',
        'planned',
        '2026-01-02',
        null,
      );
      open = Task(
        'open',
        'p',
        'v1',
        'Open work',
        false,
        null,
        '',
        'normal',
        '2026-01-03',
      );
      done = Task(
        'done',
        'p',
        'v1',
        'Finished work',
        true,
        '2026-01-04T10:00:00.000Z',
        '',
        'normal',
        '2026-01-03',
      );
      state.projects.add(project);
      state.versions.addAll([current, next]);
      state.tasks.addAll([open, done]);
    });

    test('moving leftovers to next checklist ships, activates and logs', () {
      shipVersion(state, project, current, 'next');
      expect(current.status, 'shipped');
      expect(current.shippedAt, isNotNull);
      expect(next.status, 'active');
      expect(open.versionId, next.id);
      expect(done.versionId, current.id);
      expect(state.history.first.text, 'Moved 1 open task(s) to v2');
      expect(state.history[1].text, 'Shipped v1');
      expect(orderedVersions(state, project.id).first.id, next.id);
    });

    test('moving leftovers to Backlog retains tasks and logs', () {
      shipVersion(state, project, current, 'backlog');
      expect(open.versionId, isNull);
      expect(done.versionId, current.id);
      expect(next.status, 'active');
      expect(state.history.first.text, 'Moved 1 open task(s) to Backlog');
      expect(state.history[1].text, 'Shipped v1');
    });

    test('leaving leftovers keeps them on the shipped checklist', () {
      shipVersion(state, project, current, 'keep');
      expect(open.versionId, current.id);
      expect(done.versionId, current.id);
      expect(next.status, 'active');
      expect(state.history, hasLength(1));
      expect(state.history.single.text, 'Shipped v1');
    });
  });

  test('deleting a checklist moves its tasks to Backlog; deleting a project removes all', () {
    final state = AppState();
    final project = Project('p', 'Planner', '', 'active', '2026-01-01');
    final version = Version(
      'v',
      'p',
      'v1',
      '',
      '',
      'active',
      '2026-01-01',
      null,
    );
    final task = Task(
      't',
      'p',
      'v',
      'Task',
      false,
      null,
      '',
      'normal',
      '2026-01-02',
    );
    state.projects.add(project);
    state.versions.add(version);
    state.tasks.add(task);
    state.history.add(
      HistoryEntry(nowIso(), 'task', 'Earlier task change', 'p'),
    );
    deleteChecklist(state, project, version);
    expect(state.versions, isEmpty);
    expect(state.tasks.single.versionId, isNull);
    expect(state.history.first.text, 'Deleted checklist v1');
    deleteProject(state, project);
    expect(state.projects, isEmpty);
    expect(state.tasks, isEmpty);
    expect(state.history, isEmpty);
  });
}
