import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/widgets/searchable_select.dart';
import '../accounts/users_data.dart'
    show auditActionLabels, auditTargetLabels, uuidPattern;
import '../admin_data.dart' show titleFromCode;
import '../admin_links.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'operations_data.dart';

/// Every action taken in the administrators' area, newest first, with
/// filters. [targetType] and [targetId] start the filters on one record.
class AdminAuditScreen extends StatefulWidget {
  const AdminAuditScreen({super.key, this.targetType, this.targetId});

  /// Optional filters: the log of one record.
  final String? targetType;
  final String? targetId;

  @override
  State<AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends State<AdminAuditScreen> {
  late AuditFilters _filters = cleanAuditFilters((
    targetType: widget.targetType,
    targetId: widget.targetId,
    action: null,
    actorUserId: null,
  ));
  late String? _pendingType = _filters.targetType;
  late String? _pendingAction = _filters.action;
  int _version = 0;
  final _list = GlobalKey<PagedListState<AuditRecord>>();

  bool get _filtered => _filters != noAuditFilters;

  void _apply(AuditFilters next) => setState(() {
    _filters = cleanAuditFilters(next);
    _pendingType = _filters.targetType;
    _pendingAction = _filters.action;
    _version++;
  });

  void _filter() => setState(() {
    _filters = cleanAuditFilters((
      targetType: _pendingType,
      targetId: _filters.targetId,
      action: _pendingAction,
      actorUserId: _filters.actorUserId,
    ));
  });

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.audit)) {
      return const AdminPageFrame(
        title: 'Audit log',
        children: [
          RoleNoAccess(what: 'the audit log', roles: AdminRoles.audit),
        ],
      );
    }
    final f = _filters;
    final api = AuditAdmin(adminApi(context));
    final targetName = f.targetType == null
        ? 'item'
        : (auditTargetLabels[f.targetType] ?? 'item').toLowerCase();
    return AdminPageFrame(
      title: 'Audit log',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Audit log',
          "Every action taken in the administrators' area, newest first. "
              'Records are never changed or removed.',
        ),
        Semantics(
          container: true,
          label: 'Filter the audit log',
          child: Column(
            key: ValueKey('audit-filters-$_version'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SearchableSelectField<String>(
                key: const Key('audit-target'),
                label: 'What was changed',
                anyLabel: 'Anything',
                options: [
                  for (final e in auditTargetFilterLabels.entries)
                    SelectOption(e.key, e.value),
                ],
                value: _pendingType,
                onChanged: (v) => setState(() => _pendingType = v),
              ),
              const SizedBox(height: Space.x3),
              SearchableSelectField<String>(
                key: const Key('audit-action'),
                label: 'Action',
                anyLabel: 'Any action',
                options: [
                  for (final e in auditActionLabels.entries)
                    SelectOption(e.key, e.value),
                ],
                value: _pendingAction,
                onChanged: (v) => setState(() => _pendingAction = v),
              ),
              const SizedBox(height: Space.x3),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const Key('audit-filter'),
                  onPressed: _filter,
                  child: const Text('Filter'),
                ),
              ),
            ],
          ),
        ),
        if (f.targetId != null || f.actorUserId != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.x3),
            child: Wrap(
              spacing: Space.x2,
              runSpacing: Space.x2,
              children: [
                if (f.targetId != null)
                  InputChip(
                    key: const Key('audit-chip-target'),
                    label: Text('Only one $targetName'),
                    deleteButtonTooltipMessage: 'Show every $targetName',
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    deleteIcon: const Icon(Icons.close, size: 18),
                    onDeleted: () => _apply((
                      targetType: f.targetType,
                      targetId: null,
                      action: f.action,
                      actorUserId: f.actorUserId,
                    )),
                  ),
                if (f.actorUserId != null)
                  InputChip(
                    key: const Key('audit-chip-actor'),
                    label: const Text('Only one administrator'),
                    deleteButtonTooltipMessage: 'Show every administrator',
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    deleteIcon: const Icon(Icons.close, size: 18),
                    onDeleted: () => _apply((
                      targetType: f.targetType,
                      targetId: f.targetId,
                      action: f.action,
                      actorUserId: null,
                    )),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Space.x4),
        PagedList<AuditRecord>(
          key: _list,
          filters: f,
          load: (page) => api.list(f, page),
          loadingLabel: 'Loading the audit log',
          noun: ('record', 'records'),
          pagesLabel: 'Audit log pages',
          empty: _filtered
              ? EmptyBlock(
                  'No records match those filters',
                  actionLabel: 'Clear filters',
                  onAction: () => _apply(noAuditFilters),
                )
              : const EmptyBlock('Nothing has been recorded yet'),
          itemBuilder: (context, e) => AuditEntry(
            e,
            onActor: e.actorUserId != null && e.actorUserId != f.actorUserId
                ? () => _apply((
                    targetType: null,
                    targetId: null,
                    action: null,
                    actorUserId: e.actorUserId,
                  ))
                : null,
          ),
        ),
      ],
    );
  }
}

/// One record of the audit log: what was done, to what, by whom, why, and
/// what changed.
class AuditEntry extends StatelessWidget {
  const AuditEntry(this.record, {super.key, this.onActor});

  final AuditRecord record;

  /// Shows "More by …" when set.
  final VoidCallback? onActor;

  static const _linked = {'USER', 'SUBSCRIPTION', 'SUBSCRIPTION_PLAN'};

  void _openTarget(BuildContext context) {
    switch (record.targetType) {
      case 'USER':
        openAdminUser(context, record.targetId);
      case 'SUBSCRIPTION':
        openAdminSubscription(context, record.targetId);
      case 'SUBSCRIPTION_PLAN':
        openAdminPlan(context, record.targetId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = record;
    final linked =
        uuidPattern.hasMatch(e.targetId) && _linked.contains(e.targetType);
    return AdminRow(
      key: Key('audit-${e.id}'),
      title: e.actionLabel,
      badges: [ToneBadge(e.targetBadge, tone: Tone.info)],
      lines: [
        MetaText('${formatWhen(e.at)} · by ${e.actorText}'),
        if (linked)
          LinkText(
            e.targetText,
            key: Key('audit-target-${e.id}'),
            onTap: () => _openTarget(context),
          )
        else
          Text(e.targetText),
        if (e.reason.isNotEmpty) Text('Reason: ${e.reason}'),
        if (e.hasChanges)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: Key('audit-changes-${e.id}'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: const Text('What changed'),
              children: [
                if (e.before?.isNotEmpty ?? false)
                  _Changes('Before', e.before!),
                if (e.after?.isNotEmpty ?? false) _Changes('After', e.after!),
              ],
            ),
          ),
        if (onActor != null)
          LinkText(
            'More by ${e.actorText}',
            key: Key('audit-actor-${e.id}'),
            onTap: onActor!,
          ),
      ],
    );
  }
}

class _Changes extends StatelessWidget {
  const _Changes(this.title, this.values);
  final String title;
  final Map<String, dynamic> values;

  static String _value(Object? v) => switch (v) {
    null => '–',
    final Map<dynamic, dynamic> m => jsonEncode(m),
    final List<dynamic> l => jsonEncode(l),
    _ => '$v',
  };

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(bottom: Space.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          for (final e in values.entries)
            Text('${titleFromCode(e.key.toUpperCase())}: ${_value(e.value)}'),
        ],
      ),
    ),
  );
}
