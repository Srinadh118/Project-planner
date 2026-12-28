import 'dart:async';
import 'dart:convert';

import 'dart:math';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'planner.dart';

const rose = Color(0xffe11d48),
    g100 = Color(0xfff4f4f5),
    g200 = Color(0xffe4e4e7),
    g300 = Color(0xffd4d4d8),
    g500 = Color(0xff71717a);

class Palette {
  final bool dark;
  const Palette(this.dark);
  Color get ink => dark ? const Color(0xfff4f4f5) : Colors.black;
  Color get paper => dark ? const Color(0xff0b0b0d) : Colors.white;
  Color get g100 => dark ? const Color(0xff18181b) : const Color(0xfff4f4f5);
  Color get roseText => dark ? const Color(0xfffb7185) : rose;
  Color get muted => dark ? const Color(0xffa1a1aa) : g500;
  Color get track => dark ? const Color(0xff27272a) : g200;
  Color get grid => dark ? const Color(0xff3f3f46) : g300;
  Color get soft => dark ? const Color(0xff4c0519) : const Color(0xffffe4e6);
  Color get bar => dark ? const Color(0xff131316) : Colors.black;
  Color get barFg => dark ? const Color(0xfffafafa) : Colors.white;
}

void main() => runApp(const PlannerApp());

class PlannerApp extends StatefulWidget {
  const PlannerApp({super.key});
  @override
  State<PlannerApp> createState() => _PlannerAppState();
}

class _PlannerAppState extends State<PlannerApp> {
  AppState state = AppState();
  String route = '/projects';
  bool loaded = false, saved = true;
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = AppState.parse(p.getString('projectplanner.v1') ?? '');
    } catch (_) {
      state = AppState();
    }
    if (mounted) setState(() => loaded = true);
  }

  Future<void> persist() {
    state.savedAt = nowIso();
    setState(() => saved = false);
    return SharedPreferences.getInstance().then((p) async {
      await p.setString('projectplanner.v1', jsonEncode(state.json()));
      if (mounted) setState(() => saved = true);
    });
  }

  void log(String kind, String text, [String? pid]) {
    state.history.insert(0, HistoryEntry(nowIso(), kind, text, pid));
    if (state.history.length > 800)
      state.history = state.history.take(800).toList();
  }

  void go(String r) {
    setState(() => route = r);
    Navigator.of(context).pushNamed(r);
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded)
      return const MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    final pal = Palette(state.theme == 'dark');
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: pal.bar,
        systemNavigationBarColor: pal.paper,
        statusBarIconBrightness: pal.dark ? Brightness.light : Brightness.light,
        systemNavigationBarIconBrightness: pal.dark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
    return MaterialApp(
      title: 'Project Planner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: false,
        fontFamily: null,
        scaffoldBackgroundColor: pal.paper,
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: rose,
              brightness: pal.dark ? Brightness.dark : Brightness.light,
            ).copyWith(
              primary: rose,
              onPrimary: Colors.white,
              secondary: rose,
              onSecondary: Colors.white,
              tertiary: pal.muted,
              onTertiary: pal.paper,
              surface: pal.paper,
              onSurface: pal.ink,
              error: rose,
              onError: Colors.white,
            ),
        datePickerTheme: DatePickerThemeData(
          backgroundColor: pal.paper,
          headerBackgroundColor: rose,
          headerForegroundColor: Colors.white,
          dayForegroundColor: WidgetStatePropertyAll(pal.ink),
          todayForegroundColor: WidgetStatePropertyAll(pal.roseText),
          todayBorder: BorderSide(color: pal.roseText, width: 2),
          dayOverlayColor: WidgetStatePropertyAll(pal.soft),
          yearForegroundColor: WidgetStatePropertyAll(pal.ink),
        ),
      ),
      home: _PlannerShell(owner: this, palette: pal, route: '/projects'),
      onGenerateRoute: (settings) {
        final name = settings.name ?? '/projects';
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _PlannerShell(owner: this, palette: pal, route: name),
        );
      },
    );
  }
}

class _PlannerShell extends StatefulWidget {
  final _PlannerAppState owner;
  final Palette palette;
  final String route;
  const _PlannerShell({
    required this.owner,
    required this.palette,
    required this.route,
  });
  @override
  State<_PlannerShell> createState() => _PlannerShellState();
}

class _PlannerShellState extends State<_PlannerShell> {
  late String route;
  String? copiedTaskId, copiedAction;
  Timer? copyFeedbackTimer, actionCopyTimer;

  @override
  void dispose() {
    copyFeedbackTimer?.cancel();
    actionCopyTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    route = widget.route;
  }

  @override
  void didUpdateWidget(covariant _PlannerShell old) {
    super.didUpdateWidget(old);
    route = widget.route;
  }

  AppState get s => widget.owner.state;
  Palette get c => widget.palette;
  String get pid =>
      route.startsWith('/project/') ? route.substring('/project/'.length) : '';
  void log(String kind, String text, [String? pid]) =>
      widget.owner.log(kind, text, pid);
  void rerender() {
    widget.owner.persist();
    setState(() {});
  }

  void nav(String r) {
    widget.owner.route = r;
    Navigator.of(context).pushNamed(r);
  }

  @override
  Widget build(BuildContext context) {
    final title = route.startsWith('/project/')
        ? 'Project'
        : route == '/summary'
        ? 'Summary'
        : route == '/history'
        ? 'History'
        : 'Projects';
    return Scaffold(
      backgroundColor: c.paper,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: DotPainter(c.grid))),
            Column(
              children: [
                Container(
                  padding: EdgeInsets.only(
                    top: MediaQuery.of(context).padding.top,
                  ),
                  height: 66 + MediaQuery.of(context).padding.top,
                  decoration: BoxDecoration(
                    color: c.bar,
                    border: const Border(
                      bottom: BorderSide(color: rose, width: 4),
                    ),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: _settings,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 7,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'PROJECT PLANNER',
                                style: TextStyle(
                                  fontFamily: 'PressStart2P',
                                  fontSize: 8,
                                  color: rose,
                                ),
                              ),
                              Row(
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontFamily: 'PixelifySans',
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: c.barFg,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  PixelSprite(
                                    rows: const [
                                      '..X...X..',
                                      '.XXX.XXX.',
                                      '..XXXXX..',
                                      'XXX.X.XXX',
                                      '..XXXXX..',
                                      '.XXX.XXX.',
                                      '..X...X..',
                                    ],
                                    cell: 3,
                                    color: c.barFg,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        widget.owner.saved ? 'SAVED' : 'NOT SAVED',
                        style: TextStyle(
                          fontFamily: 'PressStart2P',
                          fontSize: 7,
                          color: widget.owner.saved ? c.grid : rose,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: _content(),
                      ),
                    ),
                  ),
                ),
                Container(
                  height: 68,
                  decoration: BoxDecoration(
                    color: c.paper,
                    border: Border(top: BorderSide(color: c.ink, width: 3)),
                  ),
                  child: Row(
                    children: [
                      _tab('/projects', 'Projects', Icons.dashboard_outlined),
                      _tab('/summary', 'Summary', Icons.bar_chart),
                      _tab('/history', 'History', Icons.access_time),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(String r, String label, IconData icon) {
    final active =
        route == r || (route.startsWith('/project/') && r == '/projects');
    return Expanded(
      child: PressedFeedback(
        key: ValueKey('pressed-tab-$label'),
        builder: (_) => InkWell(
          onTap: () => nav(r),
          child: Container(
            color: active ? rose : Colors.transparent,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: active ? Colors.white : c.muted),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'PixelifySans',
                    fontWeight: FontWeight.bold,
                    color: active ? Colors.white : c.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    if (route == '/summary') return _summary();
    if (route == '/history') return _history();
    if (route.startsWith('/project/')) return _detail();
    return _projects();
  }

  Widget _scroll(List<Widget> children) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [...children, const SizedBox(height: 92)],
    ),
  );
  List<Project> get projects => [...s.projects]
    ..sort((a, b) {
      if (a.status == 'active' && b.status != 'active') return -1;
      if (b.status == 'active' && a.status != 'active') return 1;
      return a.createdAt.compareTo(b.createdAt);
    });
  List<Task> get allTasks => s.tasks;
  Widget _projects() {
    final done = allTasks.where((t) => t.done).length,
        soon = allTasks
            .where(
              (t) =>
                  !t.done &&
                  t.due.isNotEmpty &&
                  daysTo(t.due) >= 0 &&
                  daysTo(t.due) <= 7,
            )
            .length,
        late = allTasks
            .where((t) => !t.done && t.due.isNotEmpty && daysTo(t.due) < 0)
            .length;
    return _scroll([
      _stats(
        [
          [
            '${s.projects.where((p) => p.status == 'active').length}',
            'ACTIVE PROJECTS',
          ],
          ['$done/${allTasks.length}', 'TASKS DONE'],
          ['$soon', 'DUE THIS WEEK'],
          ['$late', 'OVERDUE'],
        ],
        warnIndex: soon > 0 ? 2 : -1,
        badIndex: late > 0 ? 3 : -1,
      ),
      const SizedBox(height: 19),
      _section(
        'Projects',
        right: [
          _smallButton('Import', () => _importDialog()),
          _primary('+ New project', () => _projectDialog()),
        ],
      ),
      if (projects.isEmpty)
        _empty(
          'No projects yet',
          'Start with something you are building. Break v1 into tasks, set a target date for it, and tick things off as you go.',
          'trophy',
          () => _projectDialog(),
        )
      else
        ...projects.map(_projectCard),
    ]);
  }

  Widget _projectCard(Project p) {
    final ts = projectTasks(s, p.id),
        vs = orderedVersions(s, p.id),
        cur = vs
            .where((v) => v.status == 'active' || v.status == 'planned')
            .firstOrNull,
        late = ts
            .where((t) => !t.done && t.due.isNotEmpty && daysTo(t.due) < 0)
            .length;
    return PressedFeedback(
      key: ValueKey('pressed-card-${p.id}'),
      builder: (pressed) => GestureDetector(
        onTap: () => nav('/project/${p.id}'),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: c.paper,
            border: Border.all(color: c.ink, width: 2),
            boxShadow: pressed
                ? const []
                : [BoxShadow(color: c.ink, offset: const Offset(5, 5))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: TextStyle(
                            fontFamily: 'PixelifySans',
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            color: c.ink,
                          ),
                        ),
                        if (p.desc.isNotEmpty)
                          Text(
                            p.desc,
                            style: TextStyle(color: c.muted, fontSize: 13),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    color: c.ink,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      '${pct(ts)}%',
                      style: const TextStyle(
                        fontFamily: 'PixelifySans',
                        fontSize: 25,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              _bar(pct(ts)),
              const SizedBox(height: 9),
              Wrap(
                spacing: 8,
                runSpacing: 5,
                children: [
                  if (cur != null)
                    _chip(cur.name, 'ver')
                  else
                    _chip(
                      vs.isEmpty ? 'No version yet' : 'All versions shipped',
                      '',
                    ),
                  if (cur?.target.isNotEmpty == true) ...[
                    _chip(
                      '${fmtDate(cur!.target)} · ${relDay(cur.target)}',
                      daysTo(cur.target) < 0
                          ? 'bad'
                          : daysTo(cur.target) <= 3
                          ? 'warn'
                          : '',
                    ),
                  ],
                  Text(
                    '${ts.where((t) => t.done).length}/${ts.length} tasks',
                    style: TextStyle(color: c.muted, fontSize: 12),
                  ),
                  if (late > 0) _chip('$late overdue', 'bad'),
                  if (p.status != 'active') _chip(p.status, ''),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detail() {
    final p = s.projects.where((x) => x.id == pid).firstOrNull;
    if (p == null)
      return _empty(
        'Project not found',
        'It may have been deleted.',
        '',
        () => nav('/projects'),
        button: 'Back to projects',
      );
    final ts = projectTasks(s, p.id),
        vs = orderedVersions(s, p.id),
        act = vs.where((v) => v.status == 'active').firstOrNull,
        done = ts.where((t) => t.done).length,
        late = ts
            .where((t) => !t.done && t.due.isNotEmpty && daysTo(t.due) < 0)
            .length;
    return _scroll([
      Row(
        children: [
          _squareButton('←', () => nav('/projects')),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  style: TextStyle(
                    fontFamily: 'PixelifySans',
                    fontSize: 24,
                    color: c.ink,
                  ),
                ),
                if (p.desc.isNotEmpty)
                  Text(p.desc, style: TextStyle(color: c.muted, fontSize: 13)),
              ],
            ),
          ),
          _squareButton('⋯', () => _projectSettings(p)),
        ],
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.paper,
          border: Border.all(color: c.ink, width: 2),
          boxShadow: [BoxShadow(color: c.ink, offset: const Offset(5, 5))],
        ),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  'OVERALL PROGRESS',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    color: c.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  '${pct(ts)}%',
                  style: TextStyle(
                    fontFamily: 'PixelifySans',
                    fontSize: 40,
                    color: c.ink,
                  ),
                ),
              ],
            ),
            _bar(pct(ts), big: true),
            const SizedBox(height: 7),
            Text(
              '$done of ${ts.length} done · ${ts.where((t) => t.done && DateTime.tryParse(t.doneAt ?? '')?.isAfter(DateTime.now().subtract(const Duration(days: 7))) == true).length} finished this week${late > 0 ? ' · $late overdue' : ''}${act != null && act.target.isNotEmpty ? ' · now: ${act.name} · ${relDay(act.target)}' : ''}',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10,
                color: c.muted,
              ),
            ),
            const SizedBox(height: 8),
            const MemphisStrip(),
          ],
        ),
      ),
      const SizedBox(height: 21),
      _section(
        'Checklist',
        right: [Text('${ts.length} tasks', style: TextStyle(color: c.muted))],
      ),
      _addTask(p, vs),
      for (final v in vs) _checkGroup(p, v),
      if (ts.any((t) => t.versionId == null))
        _backlog(p, ts.where((t) => t.versionId == null).toList()),
      if (vs.isEmpty && ts.isEmpty)
        Text(
          'No versions or tasks yet — add a version first, then break it into tasks.',
          style: TextStyle(color: c.muted),
        ),
      const SizedBox(height: 18),
      _section(
        'Versions & targets',
        right: [_smallButton('+ Version', () => _versionDialog(p))],
      ),
      if (vs.isEmpty)
        Text(
          'No versions yet. Add v1 with a target date to aim at.',
          style: TextStyle(color: c.muted),
        )
      else
        ...vs.map((v) => _versionCard(p, v)),
      if (s.history.any((h) => h.projectId == p.id)) ...[
        _section('Recent activity'),
        ...s.history
            .where((h) => h.projectId == p.id)
            .take(8)
            .map((h) => _historyTile(h)),
      ],
    ]);
  }

  Widget _addTask(Project p, List<Version> vs) {
    final title = TextEditingController(), date = TextEditingController();
    String? selected = vs.where((v) => v.status == 'active').firstOrNull?.id;
    return StatefulBuilder(
      builder: (context, local) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.paper,
          border: Border.all(color: c.ink, width: 2),
          boxShadow: [BoxShadow(color: c.ink, offset: const Offset(3, 3))],
        ),
        child: Column(
          children: [
            _input(title, 'Add a task…', max: 160),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                SizedBox(
                  width: 145,
                  child: _select<String?>(selected, [
                    const DropdownMenuItem(value: null, child: Text('Backlog')),
                    ...vs
                        .where((v) => v.status != 'shipped')
                        .map(
                          (v) => DropdownMenuItem(
                            value: v.id,
                            child: Text(v.name),
                          ),
                        ),
                  ], (x) => local(() => selected = x)),
                ),
                SizedBox(width: 130, child: _dateField(date, local)),
                _primary('Add', () {
                  if (title.text.trim().isEmpty) return;
                  final t = Task(
                    uid(),
                    p.id,
                    selected,
                    title.text.trim(),
                    false,
                    null,
                    date.text,
                    'normal',
                    nowIso(),
                  );
                  s.tasks.add(t);
                  log(
                    'task',
                    'Added task “${t.title}” to ${vs.where((v) => v.id == selected).firstOrNull?.name ?? 'Backlog'}',
                    p.id,
                  );
                  title.clear();
                  date.clear();
                  rerender();
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _checkGroup(Project p, Version v) {
    final tasks = versionTasks(s, v.id),
        open = openOrder(tasks.where((t) => !t.done)),
        finished = doneOrder(tasks.where((t) => t.done));
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.paper,
        border: Border.all(color: c.ink, width: 2),
        boxShadow: [
          BoxShadow(
            color: v.status == 'shipped' ? c.muted : c.ink,
            offset: const Offset(3, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: v.status == 'active'
                      ? rose
                      : v.status == 'shipped'
                      ? c.ink
                      : c.grid,
                  border: Border.all(color: c.ink, width: 2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${v.name}  ${tasks.where((t) => t.done).length}/${tasks.length}',
                  style: TextStyle(
                    fontFamily: 'PixelifySans',
                    fontSize: 18,
                    color: c.ink,
                  ),
                ),
              ),
              if (v.status == 'shipped')
                _chip('Shipped ${fmtDate(v.shippedAt ?? '')}', 'ok')
              else if (v.target.isNotEmpty)
                _chip(
                  '${fmtDate(v.target)} · ${relDay(v.target)}',
                  daysTo(v.target) < 0
                      ? 'bad'
                      : daysTo(v.target) <= 3
                      ? 'warn'
                      : '',
                ),
            ],
          ),
          if (v.goal.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                v.goal,
                style: TextStyle(color: c.muted, fontSize: 13),
              ),
            ),
          if (v.status != 'shipped') ...[
            _bar(pct(tasks), thin: true),
            if (v.target.isNotEmpty && open.isNotEmpty)
              Text(
                _pace(open.length, daysTo(v.target)),
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 10,
                  color: c.muted,
                ),
              ),
          ],
          if (tasks.isEmpty)
            Text(
              'No tasks yet — add one above.',
              style: TextStyle(color: c.muted),
            ),
          ...open.map((t) => _taskRow(p, t)),
          if (finished.isNotEmpty)
            Material(
              color: c.paper,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                initiallyExpanded: open.isEmpty,
                title: Text(
                  '${finished.length} done',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    color: c.muted,
                  ),
                ),
                children: finished.map((t) => _taskRow(p, t)).toList(),
              ),
            ),
        ],
      ),
    );
  }

  String _pace(int k, int d) {
    final task = k == 1 ? 'task' : 'tasks';
    if (d < 0) return '$k $task left · ${-d} day(s) past target';
    if (d == 0) return '$k $task left · due today';
    final estimate = k / (d + 1);
    return '$k $task left · $d day(s) to go${estimate >= .2 ? ' · about ${estimate.toStringAsFixed(1)}/day' : ''}';
  }

  Widget _backlog(Project p, List<Task> ts) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: c.paper,
      border: Border.all(color: c.ink, width: 2),
      boxShadow: [BoxShadow(color: c.ink, offset: const Offset(3, 3))],
    ),
    child: Column(
      children: [
        Row(
          children: [
            Container(width: 11, height: 11, color: c.grid),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Backlog · ${ts.length}',
                style: TextStyle(
                  fontFamily: 'PixelifySans',
                  fontSize: 18,
                  color: c.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'not in a version',
              style: TextStyle(color: c.muted, fontSize: 11),
            ),
          ],
        ),
        ...openOrder(ts.where((t) => !t.done)).map((t) => _taskRow(p, t)),
        if (ts.any((t) => t.done))
          Material(
            color: c.paper,
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              initiallyExpanded: ts.every((t) => t.done),
              title: Text(
                '${ts.where((t) => t.done).length} done',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: c.muted,
                ),
              ),
              children: doneOrder(ts.where((t) => t.done))
                  .map((t) => _taskRow(p, t))
                  .toList(),
            ),
          ),
      ],
    ),
  );

  Widget _taskRow(Project p, Task t) {
    return InkWell(
      onTap: () => _taskDialog(p, t),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: c.grid,
              width: 1.5,
              style: BorderStyle.solid,
            ),
          ),
        ),
        child: Row(
          children: [
            InkWell(
              onTap: () => _toggle(t),
              child: Container(
                key: ValueKey('check-${t.id}'),
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.done ? rose : c.paper,
                  border: Border.all(color: c.ink, width: 2),
                  boxShadow: [
                    BoxShadow(color: c.ink, offset: const Offset(2, 2)),
                  ],
                ),
                child: t.done
                    ? const Icon(Icons.check, color: Colors.white, size: 18)
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    style: TextStyle(
                      color: t.done ? c.muted : c.ink,
                      decoration: t.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (t.done && t.doneAt != null)
                    Text(
                      'done ${fmtDate(t.doneAt!)}',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 9,
                        color: c.muted,
                      ),
                    ),
                  if (!t.done)
                    Wrap(
                      spacing: 5,
                      children: [
                        if (t.due.isNotEmpty)
                          _chip(
                            '${fmtDate(t.due)} · ${relDay(t.due)}',
                            daysTo(t.due) < 0
                                ? 'bad'
                                : daysTo(t.due) <= 1
                                ? 'warn'
                                : '',
                          ),
                        if (t.priority == 'low') _chip('LOW', ''),
                        if (t.priority == 'high') _chip('HIGH', 'hi'),
                      ],
                    ),
                ],
              ),
            ),
            PressedFeedback(
              key: ValueKey('pressed-copy-${t.id}'),
              builder: (_) => IconButton(
                key: ValueKey('copy-${t.id}'),
                onPressed: () => _copyTask(t),
                icon: Icon(
                  t.id == copiedTaskId ? Icons.check : Icons.content_copy,
                  size: 17,
                  color: t.id == copiedTaskId ? rose : c.ink,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _copyAction(String text, String key) {
    Clipboard.setData(ClipboardData(text: text));
    actionCopyTimer?.cancel();
    setState(() => copiedAction = key);
    actionCopyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => copiedAction = null);
    });
  }

  void _copyTask(Task task) {
    Clipboard.setData(ClipboardData(text: task.title));
    copyFeedbackTimer?.cancel();
    setState(() => copiedTaskId = task.id);
    copyFeedbackTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => copiedTaskId = null);
    });
  }

  void _toggle(Task t) {
    t.done = !t.done;
    t.doneAt = t.done ? nowIso() : null;
    final v = s.versions.where((x) => x.id == t.versionId).firstOrNull;
    log(
      'task',
      '${t.done ? 'Finished' : 'Reopened'} “${t.title}” · ${v?.name ?? 'Backlog'}',
      t.projectId,
    );
    if (t.done) Clipboard.setData(ClipboardData(text: t.title));
    rerender();
  }

  Widget _versionCard(Project p, Version v) {
    final ts = versionTasks(s, v.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.paper,
        border: Border.all(color: c.ink, width: 2),
        boxShadow: [
          BoxShadow(
            color: v.status == 'shipped' ? c.muted : c.ink,
            offset: const Offset(3, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                v.name,
                style: TextStyle(
                  fontFamily: 'PixelifySans',
                  fontSize: 17,
                  color: c.ink,
                ),
              ),
              _chip(
                v.status.toUpperCase(),
                v.status == 'active'
                    ? 'live'
                    : v.status == 'shipped'
                    ? 'ok'
                    : '',
              ),
              if (v.target.isNotEmpty)
                _chip(
                  '${fmtDate(v.target)} · ${relDay(v.target)}',
                  daysTo(v.target) < 0
                      ? 'bad'
                      : daysTo(v.target) <= 3
                      ? 'warn'
                      : '',
                ),
            ],
          ),
          if (v.goal.isNotEmpty) Text(v.goal, style: TextStyle(color: c.muted)),
          _bar(pct(ts), thin: true),
          if (v.status != 'shipped' &&
              v.target.isNotEmpty &&
              ts.any((t) => !t.done))
            Text(
              _pace(ts.where((t) => !t.done).length, daysTo(v.target)),
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10,
                color: c.muted,
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${ts.where((t) => t.done).length}/${ts.length} tasks · ${pct(ts)}%',
                style: TextStyle(color: c.muted, fontSize: 11),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 3,
                  runSpacing: 4,
                  children: [
                    if (v.status == 'planned')
                      _textAction('Set active', () => _setActive(p, v)),
                    if (v.status != 'shipped')
                      _textAction('Ship', () => _shipDialog(p, v)),
                    _textAction('MD ↓', () => _mdDialog(p, v)),
                    _textAction('Edit', () => _versionEdit(p, v)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _setActive(Project p, Version v) {
    activateVersion(s, p, v);
    rerender();
  }

  Widget _summary() {
    final all = s.tasks,
        done = all.where((t) => t.done).toList(),
        late = all
            .where((t) => !t.done && t.due.isNotEmpty && daysTo(t.due) < 0)
            .length,
        week = done
            .where(
              (t) =>
                  DateTime.tryParse(t.doneAt ?? '')?.isAfter(
                    DateTime.now().subtract(const Duration(days: 7)),
                  ) ==
                  true,
            )
            .length;
    final start = DateTime.now();
    final days = List.generate(14, (i) {
      final d = DateTime(
        start.year,
        start.month,
        start.day,
      ).subtract(Duration(days: 13 - i));
      final key = localYmd(d);
      return [
        d,
        done
            .where(
              (t) =>
                  t.doneAt != null &&
                  localYmd(DateTime.parse(t.doneAt!).toLocal()) == key,
            )
            .length,
      ];
    });
    final maxN = days.map((x) => x[1] as int).fold<int>(0, max);
    final due = openOrder(
      all.where((t) => !t.done && t.due.isNotEmpty && daysTo(t.due) <= 7),
    ).take(15).toList();
    final targets =
        s.versions
            .where((v) => v.status != 'shipped' && v.target.isNotEmpty)
            .toList()
          ..sort((a, b) => a.target.compareTo(b.target));
    return _scroll([
      _stats([
        ['${pct(all)}%', 'OVERALL DONE'],
        ['${done.length}/${all.length}', 'TASKS FINISHED'],
        ['$week', 'THIS WEEK'],
        ['$late', 'OVERDUE'],
      ], badIndex: late > 0 ? 3 : -1),
      const SizedBox(height: 20),
      _section(
        'Last 14 days',
        right: [Text('tasks finished', style: TextStyle(color: c.muted))],
      ),
      Container(
        height: 145,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.paper,
          border: Border.all(color: c.ink, width: 2),
          boxShadow: [BoxShadow(color: c.ink, offset: const Offset(3, 3))],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: days.map((x) {
            final n = x[1] as int;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          Container(width: double.infinity, color: c.track),
                          if (n > 0)
                            SizedBox(
                              width: double.infinity,
                              height: maxN == 0 ? 3 : max(3, 95 * n / maxN),
                              child: CustomPaint(
                                foregroundPainter: _StripePainter(
                                  horizontal: true,
                                  period: 7,
                                ),
                                child: Container(color: rose),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      '${(x[0] as DateTime).day}',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 9,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
      const SizedBox(height: 20),
      _section(
        'Due soon',
        right: [
          Text('next 7 days + overdue', style: TextStyle(color: c.muted)),
        ],
      ),
      if (due.isEmpty)
        Text('Nothing due in the next week.', style: TextStyle(color: c.muted))
      else
        ...due.map((t) => _dueRow(t)),
      const SizedBox(height: 18),
      _section(
        'Targets ahead',
        right: [Text('version deadlines', style: TextStyle(color: c.muted))],
      ),
      if (targets.isEmpty)
        Text(
          'No version targets with dates yet.',
          style: TextStyle(color: c.muted),
        )
      else
        ...targets.map((v) {
          final p = s.projects.where((p) => p.id == v.projectId).firstOrNull;
          if (p == null) return const SizedBox();
          final ts = versionTasks(s, v.id);
          return ListTile(
            onTap: () => nav('/project/${p.id}'),
            title: Text(
              v.name,
              style: TextStyle(fontFamily: 'PixelifySans', color: c.ink),
            ),
            subtitle: Text(
              '${p.name}\n${ts.where((t) => t.done).length}/${ts.length} tasks · ${pct(ts)}%',
              style: TextStyle(color: c.muted),
            ),
            trailing: _chip(
              '${fmtDate(v.target)} · ${relDay(v.target)}',
              daysTo(v.target) < 0
                  ? 'bad'
                  : daysTo(v.target) <= 3
                  ? 'warn'
                  : '',
            ),
          );
        }),
      if (s.projects.isNotEmpty) ...[
        _section('By project'),
        ...projects.map((p) {
          final ts = projectTasks(s, p.id);
          return ListTile(
            onTap: () => nav('/project/${p.id}'),
            title: Text(
              p.name,
              style: TextStyle(fontFamily: 'PixelifySans', color: c.ink),
            ),
            trailing: Text(
              '${ts.where((t) => t.done).length}/${ts.length} · ${pct(ts)}%',
              style: TextStyle(color: c.muted),
            ),
            subtitle: _bar(pct(ts), thin: true),
          );
        }),
      ],
    ]);
  }

  Widget _dueRow(Task t) {
    final p = s.projects.where((p) => p.id == t.projectId).firstOrNull;
    if (p == null) return const SizedBox();
    final v = s.versions.where((v) => v.id == t.versionId).firstOrNull;
    return InkWell(
      onTap: () => _taskDialog(p, t),
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          border: Border.all(color: c.ink, width: 2),
          color: c.paper,
        ),
        child: Row(
          children: [
            InkWell(
              onTap: () => _toggle(t),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: c.paper,
                  border: Border.all(color: c.ink, width: 2),
                  boxShadow: [
                    BoxShadow(color: c.ink, offset: const Offset(2, 2)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title, style: TextStyle(color: c.ink)),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      _chip(
                        '${fmtDate(t.due)} · ${relDay(t.due)}',
                        daysTo(t.due) < 0
                            ? 'bad'
                            : daysTo(t.due) <= 2
                            ? 'warn'
                            : '',
                      ),
                      _chip('${p.name} · ${v?.name ?? 'Backlog'}', ''),
                    ],
                  ),
                ],
              ),
            ),
            PressedFeedback(
              key: ValueKey('pressed-due-copy-${t.id}'),
              builder: (_) => IconButton(
                key: ValueKey('due-copy-${t.id}'),
                onPressed: () => _copyTask(t),
                icon: Icon(
                  t.id == copiedTaskId ? Icons.check : Icons.content_copy,
                  size: 17,
                  color: t.id == copiedTaskId ? rose : c.ink,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _history() {
    if (s.history.isEmpty)
      return _scroll([
        _empty(
          'No history yet',
          'Everything you finish, ship or change will show up here.',
          'clipboard',
          null,
        ),
      ]);
    final map = <String, List<HistoryEntry>>{};
    for (final h in s.history) {
      final key = localYmd(DateTime.parse(h.at).toLocal());
      map.putIfAbsent(key, () => []).add(h);
    }
    final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return _scroll(
      keys.map((key) {
        final d = parseDay(key),
            today = localYmd(DateTime.now()),
            yesterday = localYmd(
              DateTime.now().subtract(const Duration(days: 1)),
            );
        final label = key == today
            ? 'Today'
            : key == yesterday
            ? 'Yesterday'
            : '${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]}, ${d.day} ${fmtDate(key).split(' ').last} ${d.year}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(
              label,
              right: [
                Text('${map[key]!.length}', style: TextStyle(color: c.muted)),
              ],
            ),
            ...map[key]!.map(_historyTile),
          ],
        );
      }).toList(),
    );
  }

  Widget _historyTile(HistoryEntry h) {
    final p = s.projects.where((p) => p.id == h.projectId).firstOrNull;
    final d = DateTime.parse(h.at).toLocal();
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.grid, width: 1.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '$hour:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10,
                color: c.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(h.text, style: TextStyle(color: c.ink)),
          ),
          if (p != null)
            Text(
              p.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 9,
                color: c.muted,
              ),
            ),
        ],
      ),
    );
  }

  Widget _stats(
    List<List<String>> items, {
    int warnIndex = -1,
    int badIndex = -1,
  }) => LayoutBuilder(
    builder: (context, box) {
      final cols = box.maxWidth < 540 ? 2 : 4;
      return GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.05,
        children: List.generate(items.length, (i) {
          final bad = i == badIndex, warn = i == warnIndex;
          return Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: warn ? c.soft : c.paper,
              border: Border.all(color: c.ink, width: 2),
              boxShadow: [BoxShadow(color: c.ink, offset: const Offset(3, 3))],
            ),
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: 6,
                    height: 6,
                    color: bad
                        ? c.ink
                        : warn
                        ? rose
                        : c.grid,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        items[i][0],
                        style: TextStyle(
                          fontFamily: 'PixelifySans',
                          fontSize: 28,
                          color: bad ? rose : c.ink,
                        ),
                      ),
                    ),
                    Text(
                      items[i][1],
                      maxLines: 2,
                      style: TextStyle(
                        fontFamily: 'PressStart2P',
                        fontSize: 7,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      );
    },
  );
  Widget _section(String label, {List<Widget> right = const []}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Container(
          width: 12,
          height: 12,
          color: rose,
          margin: const EdgeInsets.only(right: 8),
        ),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'PixelifySans',
              fontSize: 20,
              color: c.ink,
            ),
          ),
        ),
        ...right,
      ],
    ),
  );
  Widget _bar(int n, {bool thin = false, bool big = false}) => Container(
    height: thin
        ? 10
        : big
        ? 18
        : 14,
    decoration: BoxDecoration(
      color: c.track,
      border: Border.all(color: c.ink, width: 2),
    ),
    child: LayoutBuilder(
      builder: (context, b) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: b.maxWidth * n / 100,
          height:
              (thin
                  ? 10
                  : big
                  ? 18
                  : 14) -
              4,
          color: rose,
          child: CustomPaint(
            painter: _StripePainter(horizontal: false, period: thin ? 8 : 10),
          ),
        ),
      ),
    ),
  );
  Widget _chip(String text, String variant) {
    final bg = variant == 'ver'
        ? c.ink
        : variant == 'bad' || variant == 'live'
        ? rose
        : variant == 'warn' || variant == 'hi'
        ? c.soft
        : variant == 'ok'
        ? c.g100
        : c.paper;
    final fg = variant == 'ver'
        ? c.paper
        : variant == 'bad' || variant == 'live'
        ? Colors.white
        : variant == 'warn' || variant == 'hi'
        ? c.roseText
        : c.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: c.ink, width: 2),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  Widget _primary(String text, VoidCallback action) =>
      _button(text, action, fill: true);
  Widget _smallButton(String text, VoidCallback action) =>
      _button(text, action);
  Widget _textAction(String text, VoidCallback action) => Padding(
    padding: const EdgeInsets.only(left: 3),
    child: _button(text, action),
  );
  Widget _squareButton(String text, VoidCallback action) =>
      SizedBox(width: 38, height: 38, child: _button(text, action));
  Widget _copyButton(String label, String value, String key) {
    var copied = false;
    Timer? timer;
    return StatefulBuilder(
      builder: (context, local) => _primary(copied ? 'Copied' : label, () {
        _copyAction(value, key);
        local(() => copied = true);
        timer?.cancel();
        timer = Timer(const Duration(milliseconds: 1600), () {
          if (context.mounted) local(() => copied = false);
        });
      }),
    );
  }

  Widget _button(String text, VoidCallback action, {bool fill = false}) =>
      PressedFeedback(
        key: ValueKey('pressed-button-$text'),
        builder: (pressed) => InkWell(
          onTap: action,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
            decoration: BoxDecoration(
              color: fill ? rose : c.paper,
              border: Border.all(color: c.ink, width: 2),
              boxShadow: pressed
                  ? const []
                  : [BoxShadow(color: c.ink, offset: const Offset(2, 2))],
            ),
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'PixelifySans',
                fontWeight: FontWeight.bold,
                color: fill ? Colors.white : c.ink,
              ),
            ),
          ),
        ),
      );
  Widget _empty(
    String title,
    String text,
    String sprite,
    VoidCallback? action, {
    String button = '+ Start a project',
  }) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          if (sprite == 'trophy')
            PixelSprite(
              rows: const [
                '...####....',
                '..######...',
                '..######...',
                '...####....',
                '...####....',
                '..######...',
                '..######...',
                '...####....',
                '...rrrr....',
                '..rrrrrr...',
                '.########..',
                '..######...',
              ],
              cell: 6,
              color: c.ink,
            )
          else if (sprite == 'clipboard')
            PixelSprite(
              rows: const [
                '..########..',
                '..##....##..',
                '.##########.',
                '.##..rr..##.',
                '.##########.',
                '.##......##.',
                '.##########.',
                '.##......##.',
                '.##########.',
                '.##......##.',
                '.##########.',
                '............',
              ],
              cell: 6,
              color: c.ink,
            ),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'PixelifySans',
              fontSize: 26,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.muted),
          ),
          if (action != null) ...[
            const SizedBox(height: 15),
            _primary(button, action),
          ],
        ],
      ),
    ),
  );
  Widget _input(
    TextEditingController ctrl,
    String hint, {
    int max = 300,
    int lines = 1,
    TextInputType? type,
  }) => TextField(
    controller: ctrl,
    maxLength: max,
    maxLines: lines,
    minLines: lines,
    keyboardType: type,
    style: TextStyle(color: c.ink),
    decoration: InputDecoration(
      counterText: '',
      hintText: hint,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: c.ink, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: c.ink, width: 2),
      ),
      filled: true,
      fillColor: c.paper,
      contentPadding: const EdgeInsets.all(9),
    ),
  );
  Widget _dateField(TextEditingController ctrl, StateSetter update) => InkWell(
    onTap: () async {
      final init = ctrl.text.isEmpty ? DateTime.now() : parseDay(ctrl.text);
      final d = await showDatePicker(
        context: context,
        initialDate: init,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        builder: (context, child) => Theme(
          data: ThemeData(
            brightness: c.dark ? Brightness.dark : Brightness.light,
            colorScheme: ColorScheme.fromSeed(
              seedColor: rose,
              brightness: c.dark ? Brightness.dark : Brightness.light,
            ),
          ),
          child: child!,
        ),
      );
      if (d != null) update(() => ctrl.text = localYmd(d));
    },
    child: InputDecorator(
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: c.ink, width: 2),
        ),
        contentPadding: const EdgeInsets.all(9),
      ),
      child: Text(
        ctrl.text.isEmpty ? 'Due date' : fmtDate(ctrl.text),
        style: TextStyle(color: ctrl.text.isEmpty ? c.muted : c.ink),
      ),
    ),
  );
  Widget _select<T>(
    T value,
    List<DropdownMenuItem<T>> items,
    ValueChanged<T?> onChanged,
  ) => DropdownButtonFormField<T>(
    isExpanded: true,
    initialValue: value,
    items: items,
    onChanged: onChanged,
    decoration: InputDecoration(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: c.ink, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    ),
    dropdownColor: c.paper,
    style: TextStyle(color: c.ink, fontSize: 12),
  );
  Widget _dialog(String title, Widget body) {
    return Dialog(
      backgroundColor: c.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(width: 2),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'PixelifySans',
                        fontSize: 20,
                        color: c.ink,
                      ),
                    ),
                  ),
                  _squareButton('X', () => Navigator.pop(context)),
                ],
              ),
              const Divider(thickness: 3),
              Flexible(child: SingleChildScrollView(child: body)),
            ],
          ),
        ),
      ),
    );
  }

  void _push(String title, Widget body) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
          backgroundColor: c.paper,
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(66),
            child: Container(
              padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
              decoration: BoxDecoration(
                color: c.bar,
                border: const Border(bottom: BorderSide(color: rose, width: 4)),
              ),
              child: AppBar(
                title: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'PixelifySans',
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                backgroundColor: Colors.transparent,
                elevation: 0,
                leading: _squareButton('X', () => Navigator.pop(context)),
              ),
            ),
          ),
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: DotPainter(c.grid)),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: body,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _projectDialog() {
    final n = TextEditingController(),
        d = TextEditingController(),
        v = TextEditingController(),
        target = TextEditingController();
    _push(
      'New project',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Project name'),
          _input(n, 'Project name', max: 80),
          const SizedBox(height: 20),
          _label('Description'),
          _input(
            d,
            'Description',
            max: 1000,
            lines: 3,
            type: TextInputType.multiline,
          ),
          const SizedBox(height: 20),
          _label('First checklist name'),
          _input(v, 'v1', max: 40),
          const SizedBox(height: 20),
          _label('Target date'),
          _dateField(target, setState),
          const SizedBox(height: 24),
          _primary('Create project', () {
            if (n.text.trim().isEmpty) return;
            final p = Project(uid(), n.text.trim(), d.text, 'active', nowIso());
            s.projects.add(p);
            log('project', 'Started project “${p.name}”', p.id);
            if (v.text.trim().isNotEmpty) {
              final x = Version(
                uid(),
                p.id,
                v.text.trim(),
                ' ',
                target.text,
                'active',
                nowIso(),
                null,
              );
              x.goal = '';
              s.versions.add(x);
              log(
                'version',
                target.text.isEmpty
                    ? 'Added checklist ${x.name}'
                    : 'Set target for ${x.name} — ${fmtDate(target.text)}',
                p.id,
              );
            }
            rerender();
            Navigator.pop(context);
            nav('/project/${p.id}');
          }),
        ],
      ),
    );
  }

  void _versionDialog(Project p) {
    final n = TextEditingController(text: _suggested(p)),
        g = TextEditingController(),
        d = TextEditingController();
    _push(
      'New checklist',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Checklist name'),
          _input(n, 'v1', max: 40),
          const SizedBox(height: 20),
          _label('Goal'),
          _input(g, 'Goal', max: 3000, lines: 3, type: TextInputType.multiline),
          const SizedBox(height: 20),
          _label('Target date'),
          _dateField(d, setState),
          const SizedBox(height: 24),
          _primary('Save', () {
            if (n.text.trim().isEmpty) return;
            final active = !s.versions.any(
              (v) => v.projectId == p.id && v.status == 'active',
            );
            final v = Version(
              uid(),
              p.id,
              n.text.trim(),
              g.text,
              d.text,
              active ? 'active' : 'planned',
              nowIso(),
              null,
            );
            s.versions.add(v);
            log('version', 'Added checklist ${v.name}', p.id);
            rerender();
            Navigator.pop(context);
          }),
        ],
      ),
    );
  }

  String _suggested(Project p) {
    final vs = orderedVersions(s, p.id);
    final nums = vs
        .map((v) => RegExp(r'^v(\d+)', caseSensitive: false).firstMatch(v.name))
        .whereType<RegExpMatch>()
        .map((m) => int.parse(m.group(1)!))
        .toList();
    return 'v${nums.isEmpty ? vs.length + 1 : nums.reduce(max) + 1}';
  }

  void _projectSettings(Project p) {
    final n = TextEditingController(text: p.name),
        d = TextEditingController(text: p.desc);
    String st = p.status;
    _push(
      'Project settings',
      StatefulBuilder(
        builder: (context, local) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label('Project name'),
            _input(n, 'Project name', max: 80),
            const SizedBox(height: 20),
            _label('Description'),
            _input(
              d,
              'Description',
              max: 1000,
              lines: 3,
              type: TextInputType.multiline,
            ),
            const SizedBox(height: 20),
            _label('Status'),
            _select<String>(st, const [
              DropdownMenuItem(value: 'active', child: Text('Active')),
              DropdownMenuItem(value: 'paused', child: Text('Paused')),
              DropdownMenuItem(value: 'done', child: Text('Done')),
            ], (x) => local(() => st = x ?? st)),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _smallButton('Delete', () => _confirmDeleteProject(p)),
                _smallButton('Export JSON', () => _jsonDialog(p)),
                _smallButton('Export .md', () => _projectMdDialog(p)),
                _smallButton('Import JSON', _importDialog),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _smallButton('Cancel', () => Navigator.pop(context)),
                const SizedBox(width: 8),
                _primary('Save', () {
                  if (n.text.trim().isEmpty) return;
                  p.name = n.text.trim();
                  p.desc = d.text;
                  p.status = st;
                  log('project', 'Updated project “${p.name}”', p.id);
                  rerender();
                  Navigator.pop(context);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteProject(Project p) {
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Delete ${p.name}?',
        Column(
          children: [
            const Text(
              'Its checklists, tasks and history for that project go too. This cannot be undone.',
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _smallButton('Cancel', () => Navigator.pop(context)),
                const SizedBox(width: 8),
                _primary('Delete', () {
                  deleteProject(s, p);
                  rerender();
                  Navigator.pop(context);
                  Navigator.pop(context);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _versionEdit(Project p, Version v) {
    final n = TextEditingController(text: v.name),
        g = TextEditingController(text: v.goal),
        d = TextEditingController(text: v.target);
    String st = v.status;
    _push(
      'Edit checklist',
      StatefulBuilder(
        builder: (context, local) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label('Checklist name'),
            _input(n, 'v1', max: 40),
            const SizedBox(height: 20),
            _label('Goal'),
            _input(
              g,
              'Goal',
              max: 3000,
              lines: 3,
              type: TextInputType.multiline,
            ),
            const SizedBox(height: 20),
            _label('Target date'),
            _dateField(d, local),
            const SizedBox(height: 20),
            _label('Status'),
            _select<String>(st, const [
              DropdownMenuItem(value: 'planned', child: Text('Planned')),
              DropdownMenuItem(value: 'active', child: Text('Active')),
              DropdownMenuItem(value: 'shipped', child: Text('Shipped')),
            ], (x) => local(() => st = x ?? st)),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _smallButton('Delete', () => _confirmDeleteVersion(p, v)),
                const Spacer(),
                _smallButton('Cancel', () => Navigator.pop(context)),
                const SizedBox(width: 8),
                _primary('Save', () {
                  if (n.text.trim().isEmpty) return;
                  if (st == 'active') {
                    for (final x in s.versions.where(
                      (x) =>
                          x.projectId == p.id &&
                          x.id != v.id &&
                          x.status == 'active',
                    )) {
                      x.status = 'planned';
                    }
                  }
                  v.name = n.text.trim();
                  v.goal = g.text;
                  v.target = d.text;
                  v.status = st;
                  log('version', 'Updated checklist ${v.name}', p.id);
                  rerender();
                  Navigator.pop(context);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteVersion(Project p, Version v) {
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Delete ${v.name}?',
        Column(
          children: [
            Text(
              'Its ${versionTasks(s, v.id).length} task(s) go too. This cannot be undone.',
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _smallButton('Cancel', () => Navigator.pop(context)),
                const SizedBox(width: 8),
                _primary('Delete', () {
                  deleteChecklist(s, p, v);
                  rerender();
                  Navigator.pop(context);
                  Navigator.pop(context);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _taskDialog(Project p, Task t) {
    final title = TextEditingController(text: t.title);
    final due = TextEditingController(text: t.due);
    String? versionId = t.versionId;
    String priority = t.priority;
    final versions = orderedVersions(
      s,
      p.id,
    ).where((v) => v.status != 'shipped').toList();
    _push(
      'Edit task',
      StatefulBuilder(
        builder: (context, local) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label('Title'),
            _input(title, 'Title', max: 160),
            const SizedBox(height: 20),
            _label('Checklist'),
            _select<String?>(versionId, [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Backlog'),
              ),
              ...versions.map(
                (v) =>
                    DropdownMenuItem<String?>(value: v.id, child: Text(v.name)),
              ),
            ], (value) => local(() => versionId = value)),
            const SizedBox(height: 20),
            _label('Due date'),
            _dateField(due, local),
            const SizedBox(height: 20),
            _label('Priority'),
            _select<String>(priority, const [
              DropdownMenuItem(value: 'low', child: Text('Low')),
              DropdownMenuItem(value: 'normal', child: Text('Normal')),
              DropdownMenuItem(value: 'high', child: Text('High')),
            ], (value) => local(() => priority = value ?? 'normal')),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _smallButton('Delete', () => _confirmDeleteTask(p, t)),
                _smallButton('Cancel', () => Navigator.pop(context)),
                _primary('Save', () {
                  if (title.text.trim().isEmpty) return;
                  t.title = title.text.trim();
                  t.versionId = versionId;
                  t.due = due.text;
                  t.priority = priority;
                  log('task', 'Updated task “${t.title}”', p.id);
                  rerender();
                  Navigator.pop(context);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteTask(Project p, Task t) {
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Delete task?',
        Column(
          children: [
            const Text('This task is removed from the checklist.'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _smallButton('Cancel', () => Navigator.pop(context)),
                const SizedBox(width: 8),
                _primary('Delete', () {
                  s.tasks.remove(t);
                  log('task', 'Deleted task “${t.title}”', p.id);
                  rerender();
                  Navigator.pop(context);
                  Navigator.pop(context);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _shipDialog(Project p, Version v) {
    final next = orderedVersions(
          s,
          p.id,
        ).where((x) => x.id != v.id && x.status == 'planned').firstOrNull,
        open = versionTasks(s, v.id).where((t) => !t.done).toList();
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Ship ${v.name}?',
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${open.isEmpty ? 'All tasks done — nice.' : '${open.length} task(s) still open.'} Shipping marks ${v.name} as done${next == null ? '' : ' and makes ${next.name} active'}.',
            ),
            const SizedBox(height: 12),
            if (open.isNotEmpty && next != null)
              _fullWidthAction(
                'Ship & move open tasks to ${next.name}',
                () => _doShip(p, v, next, 'next'),
              ),
            if (open.isNotEmpty)
              _fullWidthAction(
                'Ship & move open tasks to Backlog',
                () => _doShip(p, v, next, 'backlog'),
              ),
            _fullWidthAction(
              'Ship ${v.name}',
              () => _doShip(p, v, next, 'keep'),
            ),
            _fullWidthAction(
              'Cancel',
              () => Navigator.pop(context),
              fill: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _fullWidthAction(
    String label,
    VoidCallback action, {
    bool fill = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SizedBox(
      width: double.infinity,
      child: _button(label, action, fill: fill),
    ),
  );

  void _doShip(Project p, Version v, Version? next, String mode) {
    shipVersion(s, p, v, mode);
    rerender();
    Navigator.pop(context);
  }

  void _mdDialog(Project p, Version v) {
    final text = mdChecklist(s, p, v),
        filename = '${safeName(p.name)} - ${safeName(v.name)}.md';
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Export .md',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${p.name} / ${v.name}', style: TextStyle(color: c.ink)),
            Text(
              '${versionTasks(s, v.id).where((t) => t.done).length}/${versionTasks(s, v.id).length} tasks done · ${pct(versionTasks(s, v.id))}% · file $filename',
              style: TextStyle(color: c.muted),
            ),
            const SizedBox(height: 8),
            _readonly(text),
            Wrap(
              children: [
                _smallButton('Download .md', () => _saveFile(filename, text)),
                _smallButton('Close', () => Navigator.pop(context)),
                _copyButton('Copy Markdown', text, 'checklist-markdown'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _projectMdDialog(Project p) {
    final text = mdProject(s, p);
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Export .md',
        Column(
          children: [
            _readonly(text),
            Wrap(
              children: [
                _smallButton(
                  'Download .md',
                  () => _saveFile('${safeName(p.name)}.md', text),
                ),
                _smallButton('Close', () => Navigator.pop(context)),
                _copyButton('Copy Markdown', text, 'project-markdown'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _jsonDialog(Project p) => _showText(
    'Export ${p.name}',
    JsonEncoder.withIndent('  ').convert(exportProject(s, p)),
  );
  void _showText(String title, String text) {
    showDialog(
      context: context,
      builder: (_) => _dialog(
        title,
        Column(
          children: [
            _readonly(text),
            Wrap(
              children: [
                _smallButton(
                  'Download .json',
                  () => _saveFile('${safeName(title)}.json', text),
                ),
                _smallButton('Close', () => Navigator.pop(context)),
                _copyButton('Copy JSON', text, 'project-json'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _readonly(String text) => Container(
    width: double.infinity,
    height: 260,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: c.dark ? const Color(0xff18181b) : g100,
      border: Border.all(color: c.ink, width: 2),
    ),
    child: SingleChildScrollView(
      child: SelectableText(
        text,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 11,
          color: c.ink,
        ),
      ),
    ),
  );
  Future<bool> _saveFile(String name, String text) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Save $name',
        fileName: name,
        bytes: bytes,
      );
      if (uri != null) return true;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: name,
              mimeType: name.endsWith('.json')
                  ? 'application/json'
                  : 'text/markdown',
            ),
          ],
          text: name,
        ),
      );
    } catch (_) {}
    return false;
  }

  void _importDialog() {
    final input = TextEditingController();
    var error = '';
    String? selectedFile;
    String? selectedSize;
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Import project',
        StatefulBuilder(
          builder: (context, local) => Column(
            children: [
              const Text(
                'Paste JSON or pick a .json file — a project, a list, or a bundle exported here. A project with the same name updates the existing one.',
              ),
              _smallButton('Pick .json file', () async {
                final x = await FilePicker.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['json'],
                );
                if (x.isNotEmpty) {
                  final file = x.first;
                  final bytes = await file.readAsBytes();
                  var content = utf8.decode(bytes, allowMalformed: true);
                  content = _cleanImportText(content);
                  if (content.trim().isEmpty) {
                    local(
                      () => error =
                          'That file is empty — pick the exported .json again.',
                    );
                    return;
                  }
                  input.text = content;
                  local(() {
                    error = '';
                    selectedFile = file.name;
                    selectedSize =
                        '${(bytes.length / 1024).toStringAsFixed(1)} KB';
                  });
                }
              }),
              if (selectedFile != null)
                Text(
                  'Selected: $selectedFile · $selectedSize',
                  style: TextStyle(color: c.muted),
                ),
              _input(
                input,
                '{ "name": "My app", "versions": [ { "name": "v1", "target": "2027-01-15", "tasks": [ { "title": "Login" } ] } ] }',
                lines: 8,
                type: TextInputType.multiline,
              ),
              if (error.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(error, style: const TextStyle(color: rose)),
                ),
              _primary(
                'Import',
                () => _importText(
                  input.text,
                  onError: (message) => local(() => error = message),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _cleanImportText(String text) {
    var value = text.replaceFirst('\uFEFF', '').trim();
    final fenced = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$')
        .firstMatch(value);
    return fenced?.group(1)?.trim() ?? value;
  }

  void _importText(
    String text, {
    bool closeOnSuccess = true,
    ValueChanged<String>? onError,
    ValueChanged<String>? onSuccess,
  }) {
    final previous = s;
    try {
      final decoded = jsonDecode(_cleanImportText(text));
      final list = decoded is List
          ? decoded
          : decoded is Map && decoded['projects'] is List
          ? decoded['projects'] as List
          : decoded is Map && decoded.containsKey('name')
          ? [decoded]
          : throw const FormatException(
              'JSON must be a project object or a list of projects.',
            );
      if (list.any(
        (raw) => raw is! Map || '${raw['name'] ?? ''}'.trim().isEmpty,
      )) {
        throw const FormatException('A project needs a "name".');
      }
      for (final raw in list.cast<Map>()) {
        final versions = raw['versions'];
        if (versions != null && versions is! List && versions is! Map) {
          throw const FormatException(
            'Project versions must be a list or object.',
          );
        }
        final entries = versions is List
            ? versions
            : versions is Map
            ? versions.values.toList()
            : const [];
        for (final version in entries) {
          if (version is! Map) {
            throw const FormatException('Each checklist must be an object.');
          }
          if (version['tasks'] != null && version['tasks'] is! List) {
            throw const FormatException('Checklist tasks must be a list.');
          }
        }
        if (raw['tasks'] != null && raw['tasks'] is! List) {
          throw const FormatException('Project tasks must be a list.');
        }
        if (raw['backlog'] != null && raw['backlog'] is! List) {
          throw const FormatException('Backlog tasks must be a list.');
        }
      }

      widget.owner.state = AppState.parse(jsonEncode(previous.json()));
      var replaced = 0;
      for (final raw in list.cast<Map>()) {
        final name = '${raw['name']}'.trim();
        var p = s.projects
            .where((x) => x.name.trim().toLowerCase() == name.toLowerCase())
            .firstOrNull;
        if (p == null) {
          p = Project(
            uid(),
            name,
            '${raw['desc'] ?? ''}',
            raw['status'] == 'paused' || raw['status'] == 'done'
                ? raw['status']
                : 'active',
            nowIso(),
          );
          s.projects.add(p);
        } else {
          replaced++;
          p.name = name;
          if (raw['desc'] != null) p.desc = '${raw['desc']}';
          if (raw['status'] == 'active' ||
              raw['status'] == 'paused' ||
              raw['status'] == 'done') {
            p.status = '${raw['status']}';
          }
          s.versions.removeWhere((v) => v.projectId == p!.id);
          s.tasks.removeWhere((t) => t.projectId == p!.id);
        }
        final versionsRaw = raw['versions'] is List
            ? raw['versions'] as List
            : raw['versions'] is Map
            ? (raw['versions'] as Map).entries
                  .map((e) => {'name': e.key, ...(e.value as Map)})
                  .toList()
            : const [];
        final byName = <String, Version>{};
        for (final rv in versionsRaw) {
          final vn = '${rv['name'] ?? ''}'.trim();
          final status = ['planned', 'active', 'shipped'].contains(rv['status'])
              ? rv['status']
              : (byName.isEmpty ? 'active' : 'planned');
          final v = Version(
            uid(),
            p.id,
            vn,
            '${rv['goal'] ?? ''}',
            validDate(rv['target']),
            status,
            nowIso(),
            rv['shippedAt']?.toString(),
          );
          s.versions.add(v);
          byName[vn.toLowerCase()] = v;
          for (final task in rv['tasks'] ?? []) {
            _importTask(p, task, v);
          }
        }
        for (final task in raw['backlog'] ?? []) _importTask(p, task, null);
        for (final task in raw['tasks'] ?? []) {
          final versionName = task is Map ? task['version'] : null;
          final key = '$versionName'.trim().toLowerCase();
          var version = byName[key];
          if (version == null && key.isNotEmpty) {
            final prefix = RegExp(r'^v?0*(\d+)$').firstMatch(key);
            if (prefix != null) {
              version = byName.entries
                  .where((entry) {
                    final match = RegExp(
                      r'^v?0*(\d)',
                      caseSensitive: false,
                    ).firstMatch(entry.key);
                    return match?.group(1) == prefix.group(1);
                  })
                  .map((entry) => entry.value)
                  .firstOrNull;
            }
          }
          _importTask(p, task, version);
        }
        final active = s.versions
            .where(
              (version) =>
                  version.projectId == p!.id && version.status == 'active',
            )
            .toList();
        for (final version in active.skip(1)) version.status = 'planned';
      }
      if (list.length > 1) {
        log(
          'import',
          'Imported ${list.length} project(s)${replaced > 0 ? ' ($replaced replaced)' : ''}',
        );
      } else {
        final p = s.projects
            .where(
              (project) =>
                  project.name.trim().toLowerCase() ==
                  '${list.single['name']}'.trim().toLowerCase(),
            )
            .first;
        final count = s.versions
            .where((version) => version.projectId == p.id)
            .length;
        final taskCount = projectTasks(s, p.id).length;
        log(
          'import',
          '${replaced > 0 ? 'Updated' : 'Imported'} “${p.name}” — $count checklist(s), $taskCount task(s)',
          p.id,
        );
      }
      final success = list.length > 1
          ? 'Imported ${list.length} project(s)'
          : 'Imported 1 project(s)';
      rerender();
      onSuccess?.call(success);
      if (closeOnSuccess) Navigator.pop(context);
    } catch (e) {
      widget.owner.state = previous;
      final detail = e is FormatException ? e.message : e.toString();
      onError?.call('Could not read that JSON: $detail');
      if (onError == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read that JSON: $detail')),
        );
      }
    }
  }

  void _importTask(Project p, dynamic raw, Version? v) {
    final x = raw is String
        ? {'title': raw}
        : raw is Map
        ? raw
        : <String, dynamic>{};
    final title = '${x['title'] ?? ''}'.trim();
    if (title.isEmpty) return;
    final done = x['done'] == true;
    s.tasks.add(
      Task(
        uid(),
        p.id,
        v?.id,
        title,
        done,
        done ? (x['doneAt']?.toString() ?? nowIso()) : null,
        validDate(x['due']),
        ['low', 'normal', 'high'].contains(x['priority'])
            ? x['priority']
            : 'normal',
        nowIso(),
      ),
    );
  }

  void _settings() {
    final selected = s.projects.map((p) => p.id).toSet();
    final text = TextEditingController();
    var importMode = 'new';
    var importHint = '';
    var exportHint = '';
    String? selectedFile;
    String? selectedSize;
    showDialog(
      context: context,
      builder: (_) => _dialog(
        'Settings',
        StatefulBuilder(
          builder: (context, local) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                title: Text(
                  'Dark mode',
                  style: TextStyle(color: c.ink, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Light ink on black paper.',
                  style: TextStyle(color: c.muted),
                ),
                trailing: Switch(
                  value: s.theme == 'dark',
                  activeThumbColor: rose,
                  onChanged: (v) {
                    s.theme = v ? 'dark' : 'light';
                    rerender();
                    local(() {});
                  },
                ),
              ),
              _section(
                'Export',
                right: [
                  _smallButton('All', () {
                    selected
                      ..clear()
                      ..addAll(s.projects.map((p) => p.id));
                    local(() {});
                  }),
                  _smallButton('None', () {
                    selected.clear();
                    local(() {});
                  }),
                ],
              ),
              ...projects.map(
                (p) => CheckboxListTile(
                  value: selected.contains(p.id),
                  title: Text(p.name, style: TextStyle(color: c.ink)),
                  subtitle: Text(
                    '· ${projectTasks(s, p.id).where((t) => t.done).length}/${projectTasks(s, p.id).length} tasks · ${s.versions.where((v) => v.projectId == p.id).length} version(s)',
                    style: TextStyle(color: c.muted),
                  ),
                  onChanged: (v) => local(
                    () =>
                        v == true ? selected.add(p.id) : selected.remove(p.id),
                  ),
                ),
              ),
              Wrap(
                children: [
                  _primary('Download JSON', () async {
                    final ps = projects
                        .where((p) => selected.contains(p.id))
                        .toList();
                    if (ps.isEmpty) {
                      local(
                        () => exportHint = 'Tick at least one project first.',
                      );
                      return;
                    }
                    final out = ps.map((p) => exportProject(s, p)).toList();
                    final value = const JsonEncoder.withIndent('  ')
                        .convert(out.length == 1 ? out.first : out);
                    final name = out.length == 1
                        ? '${safeName(ps.first.name)}.json'
                        : 'project-planner-${localYmd(DateTime.now())}.json';
                    final saved = await _saveFile(name, value);
                    local(
                      () => exportHint = saved
                          ? 'Downloaded'
                          : 'Download blocked — JSON copied instead.',
                    );
                  }),
                  _smallButton(
                    copiedAction == 'settings-json' ? 'Copied' : 'Copy JSON',
                    () {
                      final ps = projects
                          .where((p) => selected.contains(p.id))
                          .toList();
                      if (ps.isEmpty) {
                        local(
                          () => exportHint = 'Tick at least one project first.',
                        );
                        return;
                      }
                      final value = const JsonEncoder.withIndent('  ').convert(
                        ps.length == 1
                            ? exportProject(s, ps.first)
                            : ps.map((p) => exportProject(s, p)).toList(),
                      );
                      _copyAction(value, 'settings-json');
                      local(
                        () => exportHint =
                            'Copied ${ps.length} project(s) as JSON.',
                      );
                    },
                  ),
                  _smallButton('Download .md', () async {
                    final ps = projects
                        .where((p) => selected.contains(p.id))
                        .toList();
                    if (ps.isEmpty) {
                      local(
                        () => exportHint = 'Tick at least one project first.',
                      );
                      return;
                    }
                    final name = ps.length == 1
                        ? '${safeName(ps.first.name)}.md'
                        : 'project-planner-${localYmd(DateTime.now())}.md';
                    final value = ps
                        .map((p) => mdProject(s, p))
                        .join('\n\n---\n\n');
                    final saved = await _saveFile(name, value);
                    local(
                      () => exportHint = saved
                          ? 'Downloaded'
                          : 'Download blocked — Markdown copied instead.',
                    );
                  }),
                ],
              ),
              if (exportHint.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(exportHint, style: TextStyle(color: c.muted)),
                ),
              _section('Import'),
              const Text(
                'Paste JSON or pick a .json file — one project, a list, or a bundle exported above.',
              ),
              _smallButton('Pick .json file', () async {
                final x = await FilePicker.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['json'],
                );
                if (x.isNotEmpty) {
                  final file = x.first;
                  final bytes = await file.readAsBytes();
                  final content = _cleanImportText(
                    utf8.decode(bytes, allowMalformed: true),
                  );
                  if (content.trim().isEmpty) {
                    local(
                      () => importHint =
                          'That file is empty — pick the exported .json again.',
                    );
                  } else {
                    text.text = content;
                    local(() {
                      selectedFile = file.name;
                      selectedSize =
                          '${(bytes.length / 1024).toStringAsFixed(1)} KB';
                      importHint = '';
                    });
                  }
                }
              }),
              if (selectedFile != null)
                Text(
                  'Selected: $selectedFile · $selectedSize',
                  style: TextStyle(color: c.muted),
                ),
              _select<String>(importMode, const [
                DropdownMenuItem(
                  value: 'new',
                  child: Text('Add projects (same name updates)'),
                ),
                DropdownMenuItem(
                  value: 'replace',
                  child: Text('Replace same-name projects'),
                ),
              ], (value) => local(() => importMode = value ?? 'new')),
              _input(
                text,
                'Paste JSON',
                lines: 6,
                type: TextInputType.multiline,
              ),
              if (importHint.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    importHint,
                    style: TextStyle(
                      color: importHint.startsWith('Could not')
                          ? rose
                          : c.muted,
                    ),
                  ),
                ),
              _primary(
                'Import',
                () => _importText(
                  text.text,
                  closeOnSuccess: false,
                  onError: (message) => local(() => importHint = message),
                  onSuccess: (message) => local(() => importHint = message),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String s) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(top: 9, bottom: 4),
      child: Text(
        s.toUpperCase(),
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontWeight: FontWeight.bold,
          fontSize: 10,
          color: c.muted,
        ),
      ),
    ),
  );
}

class PressedFeedback extends StatefulWidget {
  final Widget Function(bool pressed) builder;
  const PressedFeedback({super.key, required this.builder});

  @override
  State<PressedFeedback> createState() => _PressedFeedbackState();
}

class _PressedFeedbackState extends State<PressedFeedback> {
  bool pressed = false;

  void _setPressed(bool value) {
    if (pressed != value) setState(() => pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _setPressed(true),
    onPointerUp: (_) => _setPressed(false),
    onPointerCancel: (_) => _setPressed(false),
    child: Transform.translate(
      offset: pressed ? const Offset(2, 2) : Offset.zero,
      child: widget.builder(pressed),
    ),
  );
}

class _StripePainter extends CustomPainter {
  final bool horizontal;
  final double period;
  const _StripePainter({required this.horizontal, required this.period});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.28);
    if (horizontal) {
      for (double y = 0; y < size.height; y += period) {
        canvas.drawRect(Rect.fromLTWH(0, y, size.width, 2), paint);
      }
    } else {
      for (double x = 0; x < size.width; x += period) {
        canvas.drawRect(Rect.fromLTWH(x, 0, 2, size.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StripePainter old) =>
      old.horizontal != horizontal || old.period != period;
}

class DotPainter extends CustomPainter {
  final Color color;
  DotPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (double y = 7; y < size.height; y += 14)
      for (double x = 7; x < size.width; x += 14)
        canvas.drawCircle(Offset(x, y), 1.1, p);
  }

  @override
  bool shouldRepaint(covariant DotPainter old) => old.color != color;
}

class MemphisStrip extends StatelessWidget {
  const MemphisStrip({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 34,
    width: 300,
    child: CustomPaint(painter: MemphisPainter()),
  );
}

class MemphisPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final black = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final pink = Paint()
      ..color = rose
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final path = Path()
      ..moveTo(0, 18)
      ..quadraticBezierTo(20, 0, 40, 18)
      ..quadraticBezierTo(60, 34, 80, 14);
    canvas.drawPath(path, black);
    final zig = Path()
      ..moveTo(92, 25)
      ..lineTo(102, 25)
      ..lineTo(102, 18)
      ..lineTo(112, 18)
      ..lineTo(112, 11)
      ..lineTo(122, 11)
      ..lineTo(122, 4);
    canvas.drawPath(zig, pink);
    canvas.drawCircle(const Offset(148, 17), 9, pink);
    final tri = Path()
      ..moveTo(174, 25)
      ..lineTo(184, 7)
      ..lineTo(194, 25)
      ..close();
    canvas.drawPath(tri, pink);
    for (final x in [213.0, 221.0, 229.0])
      canvas.drawCircle(Offset(x, 17), 2, black);
    for (final x in [250.0, 261.0, 272.0, 283.0])
      canvas.drawRect(
        Rect.fromLTWH(x, 5 + (x % 2) * 8, 5, 5),
        Paint()..color = rose,
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class PixelSprite extends StatelessWidget {
  final List<String> rows;
  final double cell;
  final Color color;
  const PixelSprite({
    required this.rows,
    required this.cell,
    required this.color,
    super.key,
  });
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(rows.first.length * cell, rows.length * cell),
    painter: _SpritePainter(rows, cell, color),
  );
}

class _SpritePainter extends CustomPainter {
  final List<String> rows;
  final double cell;
  final Color color;
  _SpritePainter(this.rows, this.cell, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    for (var y = 0; y < rows.length; y++)
      for (var x = 0; x < rows[y].length; x++)
        if (rows[y][x] != '.')
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            Paint()..color = rows[y][x] == 'r' ? rose : color,
          );
  }

  @override
  bool shouldRepaint(covariant _SpritePainter old) => false;
}
