import 'dart:convert';
import 'dart:math';

DateTime Function() plannerNow = DateTime.now;

String uid() => List.generate(
  11,
  (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[Random.secure().nextInt(36)],
).join();
String nowIso() => DateTime.now().toUtc().toIso8601String();
String localYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseDay(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

String fmtDate(String s) {
  if (s.isEmpty) return '';
  final d = s.length > 10 ? DateTime.parse(s).toLocal() : parseDay(s);
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${m[d.month - 1]} ${d.day}';
}

int daysTo(String s) {
  if (s.isEmpty) return 99999;
  final d = parseDay(s);
  final n = plannerNow();
  return DateTime(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime(n.year, n.month, n.day)).inDays;
}

String relDay(String s) {
  final n = daysTo(s);
  if (n == 0) return 'today';
  if (n == 1) return 'tomorrow';
  if (n == -1) return '1 day late';
  if (n < 0) return '${-n} days late';
  return 'in $n days';
}

class Project {
  String id, name, desc, status, createdAt;
  Project(this.id, this.name, this.desc, this.status, this.createdAt);
  Map<String, dynamic> json() => {
    'id': id,
    'name': name,
    'desc': desc,
    'status': status,
    'createdAt': createdAt,
  };
  static Project from(Map x) => Project(
    '${x['id'] ?? uid()}',
    '${x['name'] ?? ''}',
    '${x['desc'] ?? ''}',
    const ['active', 'paused', 'done'].contains(x['status'])
        ? x['status']
        : 'active',
    '${x['createdAt'] ?? nowIso()}',
  );
}

class Version {
  String id, projectId, name, goal, target, status, createdAt;
  String? shippedAt;
  Version(
    this.id,
    this.projectId,
    this.name,
    this.goal,
    this.target,
    this.status,
    this.createdAt,
    this.shippedAt,
  );
  Map<String, dynamic> json() => {
    'id': id,
    'projectId': projectId,
    'name': name,
    'goal': goal,
    'target': target,
    'status': status,
    'createdAt': createdAt,
    'shippedAt': shippedAt,
  };
  static Version from(Map x) => Version(
    '${x['id'] ?? uid()}',
    '${x['projectId'] ?? ''}',
    '${x['name'] ?? ''}',
    '${x['goal'] ?? ''}',
    validDate(x['target']),
    '${['planned', 'active', 'shipped'].contains(x['status']) ? x['status'] : 'planned'}',
    '${x['createdAt'] ?? nowIso()}',
    x['shippedAt']?.toString(),
  );
}

class Task {
  String id, projectId, title, due, priority, createdAt;
  String? versionId, doneAt;
  bool done;
  Task(
    this.id,
    this.projectId,
    this.versionId,
    this.title,
    this.done,
    this.doneAt,
    this.due,
    this.priority,
    this.createdAt,
  );
  Map<String, dynamic> json() => {
    'id': id,
    'projectId': projectId,
    'versionId': versionId,
    'title': title,
    'done': done,
    'doneAt': doneAt,
    'due': due,
    'priority': priority,
    'createdAt': createdAt,
  };
  static Task from(Map x) => Task(
    '${x['id'] ?? uid()}',
    '${x['projectId'] ?? ''}',
    x['versionId']?.toString(),
    '${x['title'] ?? ''}',
    x['done'] == true,
    x['doneAt']?.toString(),
    validDate(x['due']),
    const ['low', 'normal', 'high'].contains(x['priority'])
        ? x['priority']
        : 'normal',
    '${x['createdAt'] ?? nowIso()}',
  );
}

String validDate(dynamic v) {
  final s = v?.toString() ?? '';
  return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) ? s : '';
}

class HistoryEntry {
  String at, kind, text;
  String? projectId;
  HistoryEntry(this.at, this.kind, this.text, this.projectId);
  Map<String, dynamic> json() => {
    'at': at,
    'kind': kind,
    'text': text,
    'projectId': projectId,
  };
  static HistoryEntry from(Map x) => HistoryEntry(
    '${x['at'] ?? nowIso()}',
    '${x['kind'] ?? 'task'}',
    '${x['text'] ?? ''}',
    x['projectId']?.toString(),
  );
}

class AppState {
  List<Project> projects = [];
  List<Version> versions = [];
  List<Task> tasks = [];
  List<HistoryEntry> history = [];
  String theme = 'light', savedAt = '';
  Map<String, dynamic> json() => {
    'projects': projects.map((e) => e.json()).toList(),
    'versions': versions.map((e) => e.json()).toList(),
    'tasks': tasks.map((e) => e.json()).toList(),
    'history': history.map((e) => e.json()).toList(),
    'theme': theme,
    'savedAt': savedAt,
  };
  static AppState parse(String raw) {
    final s = AppState();
    try {
      final x = jsonDecode(raw);
      if (x is! Map) return s;
      s.projects = List<Project>.from(
        (x['projects'] is List ? x['projects'] as List : const <dynamic>[])
            .whereType<Map>()
            .map<Project>(Project.from),
      );
      final ids = s.projects.map((p) => p.id).toSet();
      s.versions = List<Version>.from(
        (x['versions'] is List ? x['versions'] as List : const <dynamic>[])
            .whereType<Map>()
            .map<Version>(Version.from)
            .where((v) => ids.contains(v.projectId)),
      );
      final vids = s.versions.map((v) => v.id).toSet();
      s.tasks = List<Task>.from(
        (x['tasks'] is List ? x['tasks'] as List : const <dynamic>[])
            .whereType<Map>()
            .map<Task>(Task.from)
            .where(
              (t) =>
                  ids.contains(t.projectId) &&
                  (t.versionId == null || vids.contains(t.versionId)),
            ),
      );
      s.history = List<HistoryEntry>.from(
        (x['history'] is List ? x['history'] as List : const <dynamic>[])
            .whereType<Map>()
            .map<HistoryEntry>(HistoryEntry.from)
            .take(800),
      );
      s.theme = x['theme'] == 'dark' ? 'dark' : 'light';
      s.savedAt = '${x['savedAt'] ?? ''}';
    } catch (_) {}
    return s;
  }
}

List<Version> orderedVersions(AppState s, String pid) {
  final a = s.versions.where((v) => v.projectId == pid).toList();
  const rank = {'active': 0, 'planned': 1, 'shipped': 2};
  a.sort((x, y) {
    final r = (rank[x.status] ?? 1).compareTo(rank[y.status] ?? 1);
    return r != 0 ? r : unpublishedCompare(x, y);
  });
  return a;
}

int unpublishedCompare(Version a, Version b) =>
    a.createdAt.compareTo(b.createdAt);
List<Task> openOrder(Iterable<Task> input) {
  final a = input.toList();
  a.sort((x, y) {
    if (x.due.isEmpty && y.due.isNotEmpty) return 1;
    if (y.due.isEmpty && x.due.isNotEmpty) return -1;
    final d = x.due.compareTo(y.due);
    return d != 0 ? d : x.createdAt.compareTo(y.createdAt);
  });
  return a;
}

List<Task> doneOrder(Iterable<Task> input) {
  final indexed = input.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final doneAt = (b.value.doneAt ?? '').compareTo(a.value.doneAt ?? '');
    return doneAt != 0 ? doneAt : a.key.compareTo(b.key);
  });
  return indexed.map((entry) => entry.value).toList();
}

int pct(Iterable<Task> ts) {
  final a = ts.toList();
  return a.isEmpty
      ? 0
      : (a.where((t) => t.done).length * 100 / a.length).round();
}

List<Task> versionTasks(AppState s, String id) =>
    s.tasks.where((t) => t.versionId == id).toList();
List<Task> projectTasks(AppState s, String id) =>
    s.tasks.where((t) => t.projectId == id).toList();
String safeName(String s) => s
    .replaceAll(RegExp(r'[/\\:*?"<>|\s]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');
List<Task> exportOrder(Iterable<Task> ts) => [
  ...openOrder(ts.where((t) => !t.done)),
  ...doneOrder(ts.where((t) => t.done)),
];

void _appendHistory(AppState state, String kind, String text, String? pid) {
  state.history.insert(0, HistoryEntry(nowIso(), kind, text, pid));
  if (state.history.length > 800) {
    state.history = state.history.take(800).toList();
  }
}

void activateVersion(AppState state, Project project, Version version) {
  for (final current in state.versions.where(
    (item) => item.projectId == project.id && item.status == 'active',
  )) {
    if (current.id != version.id) current.status = 'planned';
  }
  version.status = 'active';
  _appendHistory(state, 'version', 'Made ${version.name} active', project.id);
}

Version? shipVersion(
  AppState state,
  Project project,
  Version version,
  String leftoverMode,
) {
  final next = orderedVersions(state, project.id)
      .where((item) => item.id != version.id && item.status == 'planned')
      .firstOrNull;
  final open = versionTasks(
    state,
    version.id,
  ).where((task) => !task.done).toList();
  version.status = 'shipped';
  version.shippedAt = nowIso();
  if (leftoverMode == 'next' && next != null) {
    for (final task in open) {
      task.versionId = next.id;
    }
  } else if (leftoverMode == 'backlog') {
    for (final task in open) {
      task.versionId = null;
    }
  }
  if (next != null) next.status = 'active';
  _appendHistory(state, 'ship', 'Shipped ${version.name}', project.id);
  if (open.isNotEmpty && leftoverMode != 'keep') {
    final destination = leftoverMode == 'next' ? next?.name : 'Backlog';
    _appendHistory(
      state,
      'task',
      'Moved ${open.length} open task(s) to $destination',
      project.id,
    );
  }
  return next;
}

void deleteChecklist(AppState state, Project project, Version version) {
  for (final task in state.tasks.where(
    (item) => item.versionId == version.id,
  )) {
    task.versionId = null;
  }
  state.versions.removeWhere((item) => item.id == version.id);
  _appendHistory(
    state,
    'version',
    'Deleted checklist ${version.name}',
    project.id,
  );
}

void deleteProject(AppState state, Project project) {
  state.projects.removeWhere((item) => item.id == project.id);
  state.versions.removeWhere((item) => item.projectId == project.id);
  state.tasks.removeWhere((item) => item.projectId == project.id);
  state.history.removeWhere((item) => item.projectId == project.id);
}

String mdProject(AppState s, Project p) {
  final all = projectTasks(s, p.id), lines = <String>['# ${p.name}', ''];
  if (p.desc.isNotEmpty) lines.addAll(['> ${p.desc}', '']);
  lines.addAll([
    '- Status: **${p.status}**',
    '- Progress: **${pct(all)}%** (${all.where((t) => t.done).length}/${all.length} tasks)',
  ]);
  for (final v in orderedVersions(s, p.id)) {
    final ts = versionTasks(s, v.id);
    lines.addAll(['', '## ${v.name} · ${v.status}', '']);
    if (v.goal.isNotEmpty) lines.addAll(['**Goal:** ${v.goal}', '']);
    if (v.target.isNotEmpty)
      lines.addAll([
        '**Target:** ${fmtDate(v.target)}${v.status != 'shipped' ? ' (${relDay(v.target)})' : ''}',
        '',
      ]);
    lines.addAll([
      '**Progress:** ${ts.where((t) => t.done).length}/${ts.length} tasks · ${pct(ts)}%',
      '',
    ]);
    if (ts.isEmpty) lines.add('_No tasks yet._');
    for (final t in exportOrder(ts)) {
      var suffix = '';
      if (t.done && t.doneAt != null)
        suffix = ' _(done ${fmtDate(t.doneAt!)})_';
      else if (!t.done && t.due.isNotEmpty)
        suffix = ' _(due ${fmtDate(t.due)} · ${relDay(t.due)})_';
      if (!t.done && t.priority == 'high') suffix += ' `high`';
      lines.add('- [${t.done ? 'x' : ' '}] ${t.title}$suffix');
    }
  }
  final back = all.where((t) => t.versionId == null).toList();
  if (back.isNotEmpty) {
    lines.addAll(['', '## Backlog', '']);
    for (final t in exportOrder(back)) {
      var suffix = '';
      if (t.done && t.doneAt != null)
        suffix = ' _(done ${fmtDate(t.doneAt!)})_';
      else if (!t.done && t.due.isNotEmpty)
        suffix = ' _(due ${fmtDate(t.due)} · ${relDay(t.due)})_';
      if (!t.done && t.priority == 'high') suffix += ' `high`';
      lines.add('- [${t.done ? 'x' : ' '}] ${t.title}$suffix');
    }
  }
  return '${lines.join('\n')}\n';
}

String mdChecklist(AppState s, Project p, Version v) {
  final ts = versionTasks(s, v.id),
      o = openOrder(ts.where((t) => !t.done)),
      d = doneOrder(ts.where((t) => t.done)),
      lines = <String>[
        '# ${p.name} — ${v.name}',
        '',
        '- Project: **${p.name}**${p.desc.isNotEmpty ? ' — ${p.desc}' : ''}',
        '- Checklist: **${v.name}** · ${v.status}',
      ];
  if (v.goal.isNotEmpty) lines.add('- Goal: ${v.goal}');
  if (v.target.isNotEmpty)
    lines.add(
      '- Target date: ${fmtDate(v.target)}${v.status != 'shipped' ? ' (${relDay(v.target)})' : ''}',
    );
  lines.addAll([
    '- Progress: ${d.length}/${ts.length} done (${pct(ts)}%) · ${o.length} remaining',
    '',
    '## Open tasks (${o.length})',
    '',
  ]);
  if (o.isEmpty)
    lines.add(ts.isEmpty ? '_No tasks yet._' : '_None — all done._');
  for (final t in o) {
    final parts = <String>[];
    if (t.due.isNotEmpty) parts.add('due ${fmtDate(t.due)}');
    if (t.priority == 'high') parts.add('high priority');
    lines.add(
      '- [ ] ${t.title}${parts.isEmpty ? '' : ' _(${parts.join(', ')})_'}',
    );
  }
  if (d.isNotEmpty) {
    lines.addAll(['', '## Done tasks (${d.length})', '']);
    for (final t in d) {
      final parts = <String>[];
      if (t.doneAt != null) parts.add('done ${fmtDate(t.doneAt!)}');
      if (t.priority == 'high') parts.add('high priority');
      lines.add(
        '- [x] ${t.title}${parts.isEmpty ? '' : ' _(${parts.join(', ')})_'}',
      );
    }
  }
  lines.add('');
  return lines.join('\n');
}

Map<String, dynamic> exportProject(AppState s, Project p) {
  final out = <String, dynamic>{
    'name': p.name,
    'desc': p.desc,
    'status': p.status,
    'versions': orderedVersions(s, p.id).map((v) {
      final x = <String, dynamic>{
        'name': v.name,
        'status': v.status,
        'tasks': exportOrder(versionTasks(s, v.id))
            .map(
              (t) => {
                'title': t.title,
                'due': t.due,
                'priority': t.priority,
                'done': t.done,
                'doneAt': t.doneAt,
              },
            )
            .toList(),
      };
      if (v.goal.isNotEmpty) x['goal'] = v.goal;
      if (v.target.isNotEmpty) x['target'] = v.target;
      return x;
    }).toList(),
  };
  final b = exportOrder(
    projectTasks(s, p.id).where((t) => t.versionId == null),
  );
  if (b.isNotEmpty)
    out['backlog'] = b
        .map(
          (t) => {
            'title': t.title,
            'due': t.due,
            'priority': t.priority,
            'done': t.done,
            'doneAt': t.doneAt,
          },
        )
        .toList();
  return out;
}
