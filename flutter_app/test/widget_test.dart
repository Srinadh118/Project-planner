import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/main.dart';
import 'package:flutter_app/planner.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _assertPressedTranslation(
  WidgetTester tester,
  Finder target,
) async {
  final gesture = await tester.startGesture(tester.getCenter(target));
  await tester.pump();
  final transform = tester.widget<Transform>(
    find.descendant(of: target, matching: find.byType(Transform)).first,
  );
  expect(transform.transform.getTranslation().x, 2);
  expect(transform.transform.getTranslation().y, 2);
  await gesture.up();
  await tester.pump();
}

AppState _seededState({bool allDone = false}) {
  final state = AppState();
  final project = Project(
    'p',
    'Planner fixture',
    'Layout test project',
    'active',
    nowIso(),
  );
  final active = Version(
    'v1',
    'p',
    'v1',
    'Active checklist',
    '2027-01-15',
    'active',
    nowIso(),
    null,
  );
  final planned = Version(
    'v2',
    'p',
    'v2',
    'Next checklist',
    '2027-02-01',
    'planned',
    nowIso(),
    null,
  );
  state.projects.add(project);
  state.versions.addAll([active, planned]);
  state.tasks.addAll([
    Task(
      'open',
      'p',
      'v1',
      'Open fixture task',
      allDone,
      allDone ? nowIso() : null,
      '2027-01-05',
      'high',
      nowIso(),
    ),
    Task(
      'done',
      'p',
      'v1',
      'Done fixture task',
      true,
      nowIso(),
      '',
      'normal',
      nowIso(),
    ),
    Task(
      'backlog-open',
      'p',
      null,
      'Backlog fixture task',
      false,
      null,
      '',
      'normal',
      nowIso(),
    ),
  ]);
  return state;
}

Future<void> _mount(
  WidgetTester tester,
  double width, {
  AppState? state,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  SharedPreferences.setMockInitialValues({
    if (state != null) 'projectplanner.v1': jsonEncode(state.json()),
  });
  await tester.pumpWidget(const PlannerApp());
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  for (final width in [360.0, 1200.0]) {
    testWidgets(
      'projects, detail, summary, history and settings fit at ${width.toInt()}px',
      (tester) async {
        await _mount(tester, width, state: _seededState());
        expect(find.text('Projects'), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Planner fixture').first);
        await tester.pumpAndSettle();
        expect(find.text('Checklist'), findsOneWidget);
        expect(find.text('Versions & targets'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Summary').last);
        await tester.pumpAndSettle();
        expect(find.text('Last 14 days'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('History').last);
        await tester.pumpAndSettle();
        expect(find.text('No history yet'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('PROJECT PLANNER'));
        await tester.pumpAndSettle();
        expect(find.text('Dark mode'), findsOneWidget);
        expect(tester.takeException(), isNull);
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  }

  testWidgets('buttons, cards, tabs and icon buttons press by 2px', (
    tester,
  ) async {
    await _mount(tester, 360, state: _seededState());
    await _assertPressedTranslation(
      tester,
      find.byKey(const ValueKey('pressed-button-+ New project')),
    );
    await tester.tap(find.byKey(const ValueKey('pressed-button-X')));
    await tester.pumpAndSettle();
    await _assertPressedTranslation(
      tester,
      find.byKey(const ValueKey('pressed-card-p')),
    );
    await tester.pumpAndSettle();
    await _assertPressedTranslation(
      tester,
      find.byKey(const ValueKey('pressed-copy-open')),
    );
    await tester.pumpAndSettle();
    await _assertPressedTranslation(
      tester,
      find.byKey(const ValueKey('pressed-tab-Summary')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'task copy button shows a rose check and ticking copies task title',
    (tester) async {
      final state = _seededState();
      await _mount(tester, 360, state: state);
      await tester.tap(find.text('Planner fixture').first);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('copy-open')));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.check)).color,
        const Color(0xffe11d48),
      );
      await tester.pump(const Duration(milliseconds: 1250));
      expect(find.byKey(const ValueKey('copy-open')), findsOneWidget);
      expect(find.byIcon(Icons.content_copy), findsWidgets);

      String? clipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboardText = (call.arguments as Map)['text'] as String?;
            }
            if (call.method == 'Clipboard.getData')
              return {'text': clipboardText};
            return null;
          });
      await tester.tap(find.byKey(const ValueKey('check-open')));
      await tester.pumpAndSettle();
      expect(clipboardText, 'Open fixture task');
    },
  );

  for (final choice in ['next', 'backlog', 'keep']) {
    testWidgets('ship dialog applies $choice leftover choice', (tester) async {
      final state = _seededState();
      await _mount(tester, 360, state: state);
      await tester.tap(find.text('Planner fixture').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ship').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ship').first);
      await tester.pumpAndSettle();
      final action = switch (choice) {
        'next' => 'Ship & move open tasks to v2',
        'backlog' => 'Ship & move open tasks to Backlog',
        _ => 'Ship v1',
      };
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      final stored = AppState.parse(prefs.getString('projectplanner.v1')!);
      final shipped = stored.versions.singleWhere((item) => item.id == 'v1');
      final next = stored.versions.singleWhere((item) => item.id == 'v2');
      final open = stored.tasks.singleWhere((item) => item.id == 'open');
      expect(shipped.status, 'shipped');
      expect(shipped.shippedAt, isNotNull);
      expect(next.status, 'active');
      expect(open.versionId, switch (choice) {
        'next' => 'v2',
        'backlog' => null,
        _ => 'v1',
      });
      expect(stored.history.any((entry) => entry.text == 'Shipped v1'), isTrue);
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  testWidgets('malformed import leaves persisted state unchanged', (
    tester,
  ) async {
    final state = _seededState();
    await _mount(tester, 360, state: state);
    await tester.tap(find.text('Import').first);
    await tester.pumpAndSettle();
    final jsonField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.maxLines == 8,
    );
    await tester.enterText(jsonField, '{bad JSON');
    await tester.tap(find.text('Import').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not read that JSON:'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    final stored = AppState.parse(prefs.getString('projectplanner.v1')!);
    expect(stored.projects.map((project) => project.name), ['Planner fixture']);
    expect(stored.tasks, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('bulk import replaces by name and resolves numeric versions', (
    tester,
  ) async {
    await _mount(tester, 360, state: _seededState());
    await tester.tap(find.text('Import').first);
    await tester.pumpAndSettle();
    final jsonField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.maxLines == 8,
    );
    await tester.enterText(
      jsonField,
      '[{"name":" planner FIXTURE ","versions":{"v2":{"tasks":["existing replacement"]}},"tasks":[{"title":"numeric version","version":"2"}]},{"name":"Second Project","versions":[{"name":"v1","tasks":["new task"]}]}]',
    );
    await tester.tap(find.text('Import').last);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final stored = AppState.parse(prefs.getString('projectplanner.v1')!);
    expect(
      stored.projects.where(
        (project) => project.name.toLowerCase() == 'planner fixture',
      ),
      hasLength(1),
    );
    expect(stored.projects, hasLength(2));
    final fixture = stored.projects.singleWhere(
      (project) => project.name == 'planner FIXTURE',
    );
    final importedVersions = orderedVersions(stored, fixture.id);
    expect(importedVersions, hasLength(1));
    expect(importedVersions.single.name, 'v2');
    expect(
      versionTasks(
        stored,
        importedVersions.single.id,
      ).map((task) => task.title),
      containsAll(['existing replacement', 'numeric version']),
    );
    expect(stored.history.first.text, 'Imported 2 project(s) (1 replaced)');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'done checklist tasks are initially collapsed when open tasks exist',
    (tester) async {
      await _mount(tester, 360, state: _seededState());
      await tester.tap(find.text('Planner fixture').first);
      await tester.pumpAndSettle();
      expect(find.text('Done fixture task'), findsNothing);
      await tester.tap(find.text('1 done').first);
      await tester.pumpAndSettle();
      expect(find.text('Done fixture task'), findsOneWidget);
    },
  );
}
