import 'dart:io';

import 'package:flutter_app/planner.dart';

void main(List<String> args) {
  final root = Directory.current;
  final fixtureState = File('${root.parent.path}/made in rool/planner.json');
  final checklistExpected = File(
    '${root.parent.path}/react-pwa/screenshots/fixture-checklist.md',
  );
  final projectExpected = File(
    '${root.parent.path}/react-pwa/screenshots/fixture-project.md',
  );
  final state = AppState.parse(fixtureState.readAsStringSync());
  // The committed React fixtures were captured on 2026-12-25. Pin the clock so
  // relative-day strings compare deterministically on later dates.
  plannerNow = () => DateTime(2026, 12, 25);
  if (state.projects.isEmpty) {
    stderr.writeln('Fixture JSON did not load any projects.');
    exitCode = 1;
    return;
  }
  final project = state.projects.first;
  final versions = orderedVersions(state, project.id);
  if (versions.isEmpty) {
    stderr.writeln('Fixture JSON did not load the first project checklist.');
    exitCode = 1;
    return;
  }
  final actualChecklist = mdChecklist(state, project, versions.first);
  final actualProject = mdProject(state, project);
  final expectedChecklist = checklistExpected.readAsStringSync().replaceAll(
    '\r\n',
    '\n',
  );
  final expectedProjectText = projectExpected.readAsStringSync().replaceAll(
    '\r\n',
    '\n',
  );
  var matched = true;
  matched &= _compare('checklist', actualChecklist, expectedChecklist);
  matched &= _compare('project', actualProject, expectedProjectText);
  if (args.contains('--print')) {
    stdout.writeln('--- CHECKLIST MARKDOWN ---');
    stdout.write(actualChecklist);
    stdout.writeln('--- PROJECT MARKDOWN ---');
    stdout.write(actualProject);
  }
  if (args.contains('--write')) {
    File('${root.path}/tools/fixture-checklist.generated.md')
      ..createSync(recursive: true)
      ..writeAsStringSync(actualChecklist);
    File('${root.path}/tools/fixture-project.generated.md')
      ..createSync(recursive: true)
      ..writeAsStringSync(actualProject);
    stdout.writeln(
      'Wrote both complete generated Markdown fixtures to tools/.',
    );
  }
  if (!matched) exitCode = 1;
}

bool _compare(String name, String actual, String expected) {
  if (actual == expected) {
    stdout.writeln('PASS $name Markdown byte-for-byte matches React fixture.');
    return true;
  }
  final actualLines = actual.split('\n');
  final expectedLines = expected.split('\n');
  final count = actualLines.length > expectedLines.length
      ? actualLines.length
      : expectedLines.length;
  for (var i = 0; i < count; i++) {
    final a = i < actualLines.length ? actualLines[i] : '<EOF>';
    final e = i < expectedLines.length ? expectedLines[i] : '<EOF>';
    if (a != e) {
      stderr.writeln('FAIL $name Markdown differs at line ${i + 1}.');
      stderr.writeln('expected: $e');
      stderr.writeln('actual:   $a');
      return false;
    }
  }
  stderr.writeln('FAIL $name Markdown differs in bytes but not split lines.');
  return false;
}
