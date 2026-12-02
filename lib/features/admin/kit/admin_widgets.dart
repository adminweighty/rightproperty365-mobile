import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../auth/data/auth_models.dart';
import '../admin_nav.dart';
import 'admin_format.dart';

/// The colour a status is shown in. Every badge carries words too.
enum Tone { neutral, info, primary, accent, success, warning, danger }

/// A short status label in a [Tone].
class ToneBadge extends StatelessWidget {
  const ToneBadge(this.label, {super.key, this.tone = Tone.neutral});

  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (background, foreground) = switch (tone) {
      Tone.neutral => (c.sunken, c.muted),
      Tone.info => (c.infoSoft, c.info),
      Tone.primary => (c.primarySoft, c.primaryInk),
      Tone.accent => (c.accentSoft, c.accentInk),
      Tone.success => (c.successSoft, c.success),
      Tone.warning => (c.warningSoft, c.warning),
      Tone.danger => (c.dangerSoft, c.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(Radii.full),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

/// A message above a page or inside a dialog, read out when it appears.
class Notice extends StatelessWidget {
  const Notice(
    this.message, {
    super.key,
    this.tone = Tone.success,
    this.detail,
  });

  final String message;
  final String? detail;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (background, foreground, icon) = switch (tone) {
      Tone.success => (c.successSoft, c.success, Icons.check_circle_outline),
      Tone.warning => (c.warningSoft, c.warning, Icons.warning_amber_outlined),
      Tone.danger => (c.dangerSoft, c.danger, Icons.error_outline),
      _ => (c.infoSoft, c.info, Icons.info_outline),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Space.x3),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 20, color: foreground)),
            const SizedBox(width: Space.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                  if (detail != null && detail!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.x1),
                      child: Text(detail!, style: TextStyle(color: c.ink)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A page result: a message and its tone.
typedef Outcome = ({String message, Tone tone, String? detail});

Outcome done(String message, {String? detail}) =>
    (message: message, tone: Tone.success, detail: detail);
Outcome warned(String message, {String? detail}) =>
    (message: message, tone: Tone.warning, detail: detail);
Outcome failed(String message, {String? detail}) =>
    (message: message, tone: Tone.danger, detail: detail);

/// A load that failed: the API's words and a retry.
class LoadError extends StatelessWidget {
  const LoadError(this.failure, {super.key, required this.onRetry});

  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final f = failure;
    final message = f is ApiFailure
        ? (f.status == 403 ? 'You do not have access to this.' : f.message)
        : 'Something went wrong. Please try again.';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(
            message,
            tone: Tone.danger,
            detail: f is ApiFailure && f.traceId != null
                ? 'Reference: ${f.traceId}'
                : null,
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: const Key('admin-retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ),
        ],
      ),
    );
  }
}

/// A spinner with words for screen readers.
class LoadingBlock extends StatelessWidget {
  const LoadingBlock(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Space.x8),
    child: Center(
      child: Semantics(label: label, child: const CircularProgressIndicator()),
    ),
  );
}

/// Nothing to show.
class EmptyBlock extends StatelessWidget {
  const EmptyBlock(
    this.title, {
    super.key,
    this.body,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x8),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.inbox_outlined,
              size: 36,
              color: context.colors.subtle,
            ),
          ),
          const SizedBox(height: Space.x3),
          Text(title, style: text.titleMedium, textAlign: TextAlign.center),
          if (body != null) ...[
            const SizedBox(height: Space.x1),
            Text(
              body!,
              style: text.bodyMedium?.copyWith(color: context.colors.muted),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: Space.x4),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// A page heading with its explanation.
class AdminIntro extends StatelessWidget {
  const AdminIntro(this.title, this.intro, {super.key});

  final String title;
  final String intro;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: text.headlineSmall),
          ),
          const SizedBox(height: Space.x1),
          Text(
            intro,
            style: text.bodyMedium?.copyWith(color: context.colors.muted),
          ),
        ],
      ),
    );
  }
}

/// A titled card of a detail page.
class AdminSection extends StatelessWidget {
  const AdminSection({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // A Material (not a decorated box), so list tiles, checkboxes and
    // expanding rows inside it show their ink.
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: c.line),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: Space.x2),
                    // Can shrink and wrap at large text sizes.
                    Flexible(child: trailing!),
                  ],
                ],
              ),
              const SizedBox(height: Space.x3),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A label above its value.
class LabelValue extends StatelessWidget {
  const LabelValue(this.label, this.value, {super.key, this.child});

  final String label;
  final String value;

  /// Shown instead of [value], such as a link.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: text.labelMedium?.copyWith(color: context.colors.muted),
            ),
            const SizedBox(height: 2),
            child ?? Text(value, style: text.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Small grey text under a heading.
class MetaText extends StatelessWidget {
  const MetaText(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: color ?? context.colors.muted),
  );
}

/// One row of a list: badges, a title, lines under it and an optional
/// action. The whole row opens [onTap].
class AdminRow extends StatelessWidget {
  const AdminRow({
    super.key,
    required this.title,
    this.badges = const [],
    this.lines = const [],
    this.onTap,
    this.trailing,
    this.mono = false,
  });

  final String title;
  final List<Widget> badges;
  final List<Widget> lines;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(Space.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (badges.isNotEmpty) ...[
                    Wrap(
                      spacing: Space.x1,
                      runSpacing: Space.x1,
                      children: badges,
                    ),
                    const SizedBox(height: Space.x2),
                  ],
                  Text(
                    title,
                    style: text.titleMedium?.copyWith(
                      fontFamily: mono ? 'monospace' : null,
                    ),
                  ),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.x1),
                      child: line,
                    ),
                  if (trailing != null) ...[
                    const SizedBox(height: Space.x3),
                    Align(alignment: Alignment.centerLeft, child: trailing),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One choice of a [ChipBar].
typedef ChipChoice<T> = ({T value, String label});

/// Status choices as chips that wrap; the chosen one is marked.
class ChipBar<T> extends StatelessWidget {
  const ChipBar({
    super.key,
    required this.label,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'chip',
  });

  final String label;
  final List<ChipChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Wrap(
        spacing: Space.x2,
        runSpacing: Space.x2,
        children: [
          for (final c in choices)
            ChoiceChip(
              key: Key('$keyPrefix-${c.value ?? 'all'}'),
              label: Text(c.label),
              selected: c.value == selected,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => onSelected(c.value),
            ),
        ],
      ),
    ),
  );
}

/// A search box with its button.
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.label,
    required this.onSearch,
    this.initial = '',
    this.hint,
    this.maxLength = 100,
    this.fieldKey = const Key('admin-search'),
    this.buttonLabel = 'Search',
  });

  final String label;
  final String? hint;
  final String initial;
  final int maxLength;
  final ValueChanged<String> onSearch;
  final Key fieldKey;
  final String buttonLabel;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go() => widget.onSearch(_text.text.trim());

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: widget.fieldKey,
            controller: _text,
            maxLength: widget.maxLength,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _go(),
            decoration: InputDecoration(
              labelText: widget.label,
              hintText: widget.hint,
              counterText: '',
              prefixIcon: const Icon(Icons.search),
            ),
          ),
        ),
        const SizedBox(width: Space.x2),
        SizedBox(
          height: 56,
          child: FilledButton(
            key: Key('${(widget.fieldKey as ValueKey).value}-go'),
            onPressed: _go,
            child: Text(widget.buttonLabel),
          ),
        ),
      ],
    ),
  );
}

/// "Previous" and "Next" with the page between, shown when there is more
/// than one page.
class PageSwitcher extends StatelessWidget {
  const PageSwitcher({
    super.key,
    required this.page,
    required this.pages,
    required this.onPage,
    this.label = 'Pages',
  });

  final int page;
  final int pages;
  final ValueChanged<int> onPage;
  final String label;

  @override
  Widget build(BuildContext context) {
    if (pages <= 1) return const SizedBox.shrink();
    return Semantics(
      container: true,
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.x3),
        child: Row(
          children: [
            OutlinedButton.icon(
              key: const Key('page-previous'),
              onPressed: page > 1 ? () => onPage(page - 1) : null,
              icon: const Icon(Icons.chevron_left),
              label: const Text('Previous'),
            ),
            Expanded(
              child: Text('Page $page of $pages', textAlign: TextAlign.center),
            ),
            OutlinedButton.icon(
              key: const Key('page-next'),
              onPressed: page < pages ? () => onPage(page + 1) : null,
              icon: const Icon(Icons.chevron_right),
              label: const Text('Next'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A page-numbered list that reloads when [filters] change: the items, a
/// count line, and the page switcher. The page shown stays while the next
/// one loads.
class PagedList<T> extends StatefulWidget {
  const PagedList({
    super.key,
    required this.filters,
    required this.load,
    required this.itemBuilder,
    required this.loadingLabel,
    required this.empty,
    this.noun,
    this.pagesLabel = 'Pages',
  });

  /// Anything that identifies the filters; a change goes back to page 1.
  final Object filters;
  final Future<Paged<T>> Function(int page) load;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String loadingLabel;
  final Widget empty;

  /// For the count line: (one, many). None: no count line.
  final (String, String)? noun;
  final String pagesLabel;

  @override
  State<PagedList<T>> createState() => PagedListState<T>();
}

class PagedListState<T> extends State<PagedList<T>> {
  int _page = 1;
  Paged<T>? _data;
  Object? _error;
  bool _loading = false;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(PagedList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filters != widget.filters) {
      _page = 1;
      _data = null;
      reload();
    }
  }

  /// Reads the current page again.
  Future<void> reload() async {
    final ask = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.load(_page);
      if (!mounted || ask != _asked) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _go(int page) {
    _page = page;
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_error != null) return LoadError(_error!, onRetry: reload);
    if (data == null) return LoadingBlock(widget.loadingLabel);
    if (data.items.isEmpty) return widget.empty;
    final noun = widget.noun;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (noun != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Text(
              '${data.total} ${data.total == 1 ? noun.$1 : noun.$2}'
              '${data.totalPages > 1 ? ' · page ${data.page} of ${data.totalPages}' : ''}',
              key: const Key('admin-count'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        if (_loading) const LinearProgressIndicator(),
        for (final item in data.items) widget.itemBuilder(context, item),
        PageSwitcher(
          page: data.page,
          pages: data.totalPages,
          onPage: _go,
          label: widget.pagesLabel,
        ),
      ],
    );
  }
}

/// The page's frame: a title bar and a scrolling body that can be pulled
/// to refresh.
class AdminPageFrame extends StatelessWidget {
  const AdminPageFrame({
    super.key,
    required this.title,
    required this.children,
    this.onRefresh,
    this.actions,
  });

  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: children,
    );
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        child: onRefresh == null
            ? list
            : RefreshIndicator(onRefresh: onRefresh!, child: list),
      ),
    );
  }
}

/// What an administrator without the role sees.
class RoleNoAccess extends StatelessWidget {
  const RoleNoAccess({super.key, required this.what, required this.roles});

  final String what;
  final List<String> roles;

  @override
  Widget build(BuildContext context) => EmptyBlock(
    'You do not have access to $what',
    body:
        'It is for ${joinAnd([for (final r in roles) platformRoleGroupNames[r] ?? r])}.',
    actionLabel: 'Back to the overview',
    onAction: () => Navigator.of(context).maybePop(),
  );
}

/// The client administrator pages send their requests with.
ApiClient adminApi(BuildContext context) =>
    AppScope.of(context).adminPortal.api;

/// The signed-in administrator.
User? adminUserOf(BuildContext context) => AppScope.of(context).auth.user;

/// Whether the signed-in administrator holds one of [roles].
bool adminMay(BuildContext context, List<String> roles) =>
    hasAnyRole(adminUserOf(context), roles);

/// Opens an administrator screen on top of this one.
Future<T?> pushAdmin<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

/// What a [ReasonDialog] collected.
class DialogInput {
  const DialogInput({this.reason = '', this.ticked = false, this.note = ''});
  final String reason;
  final bool ticked;
  final String note;
}

/// A problem to show in an open dialog: under a field, or above the
/// buttons.
class DialogProblem {
  const DialogProblem(this.message, {this.field});
  final String message;

  /// `reason`, `note` or `confirm`; null shows it above the buttons.
  final String? field;
}

/// A confirm dialog with an optional reason, a ticked box (with its own
/// note) and a typed confirmation.
///
/// [onConfirm] does the work. It returns null to close the dialog, or a
/// problem to show while it stays open. Returns whether it was confirmed
/// and closed.
Future<bool> showReasonDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String busyLabel,
  required Future<DialogProblem?> Function(DialogInput input) onConfirm,
  String? body,
  List<String> bullets = const [],
  String? after,
  String cancelLabel = 'Cancel',
  bool danger = false,
  String? reasonLabel,
  String? reasonHint,
  bool reasonRequired = true,
  int reasonMin = 3,
  int reasonMax = 1000,
  String emptyReason = 'Write the reason.',
  String shortReason = 'Use at least 3 characters.',
  String longReason = 'Use 1000 characters or fewer.',
  String? tickLabel,
  String? tickHint,
  String? noteLabel,
  int noteMax = 1000,
  String? typeToConfirm,
  String? typeLabel,
  String typeMismatch = 'Type it exactly as shown.',
  Widget? extra,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ReasonDialog(
      title: title,
      confirmLabel: confirmLabel,
      busyLabel: busyLabel,
      onConfirm: onConfirm,
      body: body,
      bullets: bullets,
      after: after,
      cancelLabel: cancelLabel,
      danger: danger,
      reasonLabel: reasonLabel,
      reasonHint: reasonHint,
      reasonRequired: reasonRequired,
      reasonMin: reasonMin,
      reasonMax: reasonMax,
      emptyReason: emptyReason,
      shortReason: shortReason,
      longReason: longReason,
      tickLabel: tickLabel,
      tickHint: tickHint,
      noteLabel: noteLabel,
      noteMax: noteMax,
      typeToConfirm: typeToConfirm,
      typeLabel: typeLabel,
      typeMismatch: typeMismatch,
      extra: extra,
    ),
  );
  return confirmed ?? false;
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.confirmLabel,
    required this.busyLabel,
    required this.onConfirm,
    required this.body,
    required this.bullets,
    required this.after,
    required this.cancelLabel,
    required this.danger,
    required this.reasonLabel,
    required this.reasonHint,
    required this.reasonRequired,
    required this.reasonMin,
    required this.reasonMax,
    required this.emptyReason,
    required this.shortReason,
    required this.longReason,
    required this.tickLabel,
    required this.tickHint,
    required this.noteLabel,
    required this.noteMax,
    required this.typeToConfirm,
    required this.typeLabel,
    required this.typeMismatch,
    required this.extra,
  });

  final String title, confirmLabel, busyLabel, cancelLabel;
  final Future<DialogProblem?> Function(DialogInput input) onConfirm;
  final String? body, after, reasonLabel, reasonHint, tickLabel, tickHint;
  final List<String> bullets;
  final bool danger, reasonRequired;
  final int reasonMin, reasonMax, noteMax;
  final String emptyReason, shortReason, longReason;
  final String? noteLabel, typeToConfirm, typeLabel;
  final String typeMismatch;
  final Widget? extra;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  final _note = TextEditingController();
  final _typed = TextEditingController();
  bool _ticked = false;
  bool _busy = false;
  DialogProblem? _problem;

  @override
  void dispose() {
    _reason.dispose();
    _note.dispose();
    _typed.dispose();
    super.dispose();
  }

  String? _server(String field) =>
      _problem?.field == field ? _problem!.message : null;

  Future<void> _confirm() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final problem = await widget.onConfirm(
      DialogInput(
        reason: _reason.text.trim(),
        ticked: _ticked,
        note: _ticked || widget.tickLabel == null ? _note.text.trim() : '',
      ),
    );
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
    if (problem.field != null) _form.currentState!.validate();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final showNote =
        widget.noteLabel != null && (widget.tickLabel == null || _ticked);
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.body != null) Text(widget.body!),
            for (final b in widget.bullets)
              Padding(
                padding: const EdgeInsets.only(top: Space.x1, left: Space.x2),
                child: Text('• $b'),
              ),
            if (widget.after != null) ...[
              const SizedBox(height: Space.x2),
              Text(widget.after!),
            ],
            ?widget.extra,
            if (widget.typeToConfirm != null) ...[
              const SizedBox(height: Space.x4),
              TextFormField(
                key: const Key('dialog-confirm-text'),
                controller: _typed,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText:
                      widget.typeLabel ??
                      'Type ${widget.typeToConfirm} to confirm',
                ),
                validator: (v) {
                  final server = _server('confirm');
                  if (server != null) return server;
                  return (v ?? '').trim().toLowerCase() ==
                          widget.typeToConfirm!.trim().toLowerCase()
                      ? null
                      : widget.typeMismatch;
                },
              ),
            ],
            if (widget.reasonLabel != null) ...[
              const SizedBox(height: Space.x4),
              TextFormField(
                key: const Key('dialog-reason'),
                controller: _reason,
                enabled: !_busy,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: widget.reasonLabel,
                  helperText: widget.reasonHint,
                  helperMaxLines: 3,
                ),
                validator: (v) {
                  final server = _server('reason');
                  if (server != null) return server;
                  final value = (v ?? '').trim();
                  if (value.isEmpty) {
                    return widget.reasonRequired ? widget.emptyReason : null;
                  }
                  if (value.runes.length < widget.reasonMin) {
                    return widget.shortReason;
                  }
                  if (value.runes.length > widget.reasonMax) {
                    return widget.longReason;
                  }
                  return null;
                },
              ),
            ],
            if (widget.tickLabel != null) ...[
              const SizedBox(height: Space.x3),
              CheckboxListTile(
                key: const Key('dialog-tick'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _ticked,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _ticked = v ?? false),
                title: Text(widget.tickLabel!),
                subtitle: widget.tickHint == null
                    ? null
                    : Text(widget.tickHint!),
              ),
            ],
            if (showNote) ...[
              const SizedBox(height: Space.x2),
              TextFormField(
                key: const Key('dialog-note'),
                controller: _note,
                enabled: !_busy,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(labelText: widget.noteLabel),
                validator: (v) {
                  final server = _server('note');
                  if (server != null) return server;
                  return (v ?? '').trim().runes.length > widget.noteMax
                      ? 'Use ${widget.noteMax} characters or fewer.'
                      : null;
                },
              ),
            ],
            if (_problem != null && _problem!.field == null) ...[
              const SizedBox(height: Space.x3),
              Notice(_problem!.message, tone: Tone.danger),
            ],
            if (_busy) ...[
              const SizedBox(height: Space.x3),
              Text(widget.busyLabel, style: text.bodySmall),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('dialog-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          key: const Key('dialog-confirm'),
          style: widget.danger
              ? FilledButton.styleFrom(
                  backgroundColor: c.danger,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: _busy ? null : _confirm,
          child: Text(_busy ? widget.busyLabel : widget.confirmLabel),
        ),
      ],
    );
  }
}

/// A button in a danger colour.
class DangerButton extends StatelessWidget {
  const DangerButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: c.danger,
        foregroundColor: Colors.white,
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

/// A date chosen from a calendar, kept as `YYYY-MM-DD`.
class DayField extends StatelessWidget {
  const DayField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
    this.helper,
    this.error,
    this.enabled = true,
    this.clearable = false,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final DateTime? first;
  final DateTime? last;
  final String? helper;
  final String? error;
  final bool enabled;
  final bool clearable;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final lower = first ?? DateTime(now.year - 10);
    final upper = last ?? DateTime(now.year + 10);
    var initial = parseDay(value) ?? now;
    if (initial.isBefore(lower)) initial = lower;
    if (initial.isAfter(upper)) initial = upper;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: lower,
      lastDate: upper,
    );
    if (picked != null) {
      onChanged(isoDay(DateTime.utc(picked.year, picked.month, picked.day)));
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: enabled ? () => _pick(context) : null,
      child: InputDecorator(
        isEmpty: value == null || value!.isEmpty,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 3,
          errorText: error,
          enabled: enabled,
          suffixIcon: clearable && value != null && value!.isNotEmpty
              ? IconButton(
                  tooltip: 'Clear $label',
                  icon: const Icon(Icons.clear),
                  onPressed: enabled ? () => onChanged(null) : null,
                )
              : const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(value == null || value!.isEmpty ? '' : formatUtcDay(value)),
      ),
    ),
  );
}

/// Text that opens another page, at least 48 points tall.
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: TextStyle(
              color: context.colors.primary,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    ),
  );
}
