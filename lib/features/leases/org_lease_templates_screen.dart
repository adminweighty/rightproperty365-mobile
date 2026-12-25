import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme/tokens.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../admin/setup/lease_templates_data.dart' show TemplateOwner;
import '../admin/setup/lease_templates_screens.dart';
import '../workspace/workspace.dart';

/// The organisations whose lease templates the person may see: those where
/// they manage listings or draft leases. The API decides again.
List<WorkOrganisation> templateOrganisations(Workspace workspace) => [
  for (final o in workspace.organisations)
    if (o.canManageListings || o.canCreateLeases) o,
];

/// Its owner and managers design an organisation's templates.
bool managesTemplates(WorkOrganisation o) =>
    (o.role == 'OWNER' || o.role == 'MANAGER') && o.canManageListings;

/// An organisation's own lease templates: straight to them for a member of
/// one organisation, a choice first for a member of several.
class OrganisationLeaseTemplatesScreen extends StatefulWidget {
  const OrganisationLeaseTemplatesScreen({super.key});

  @override
  State<OrganisationLeaseTemplatesScreen> createState() =>
      _OrganisationLeaseTemplatesScreenState();
}

class _OrganisationLeaseTemplatesScreenState
    extends State<OrganisationLeaseTemplatesScreen> {
  Future<Workspace>? _load;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= AppScope.of(context).workspace.load();
  }

  TemplateOwner _owner(WorkOrganisation o) => TemplateOwner(
    id: o.id,
    name: o.name,
    canManage: managesTemplates(o),
    api: AppScope.of(context).api,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Workspace>(
    future: _load,
    builder: (context, snapshot) {
      final organisations = snapshot.hasData
          ? templateOrganisations(snapshot.data!)
          : const <WorkOrganisation>[];
      if (organisations.length == 1) {
        return AdminLeaseTemplatesScreen(owner: _owner(organisations.single));
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Lease templates')),
        body: AsyncView<Workspace>(
          future: _load!,
          onRetry: () => setState(() {
            _load = AppScope.of(context).workspace.load();
          }),
          builder: (context, _) => organisations.isEmpty
              ? const MessageView(
                  key: Key('templates-none'),
                  icon: Icons.description_outlined,
                  title: 'No templates to design here',
                  body:
                      'An agency or company designs its own lease templates. '
                      'You can still draft a lease from a sample under Leases.',
                )
              : ListView(
                  padding: const EdgeInsets.all(Space.x4),
                  children: [
                    Text(
                      'Whose templates?',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: Space.x3),
                    for (final o in organisations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.x3),
                        child: BrandCard(
                          key: Key('templates-org-${o.id}'),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  AdminLeaseTemplatesScreen(owner: _owner(o)),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(Space.x4),
                            child: Wrap(
                              spacing: Space.x2,
                              runSpacing: Space.x1,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  o.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                AppBadge(o.roleLabel),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      );
    },
  );
}
