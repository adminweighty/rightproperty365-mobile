import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/website_link.dart';
import '../auth/data/auth_models.dart';
import '../contacts/contacts_screens.dart';
import '../directory/presentation/my_profiles_screen.dart';
import '../tradesmen/my_services_screen.dart';
import '../workspace/workspace.dart';

/// The professional portal is for organisation members and for people with
/// a role beyond Property Seeker (landlords and property sellers among
/// them). A customer keeps the app as it is.
bool usesPortal(User? user) =>
    user != null &&
    (user.memberships.isNotEmpty || user.accountRoles.any((r) => !r.isSeeker));

/// "List My Services in the Tradesmen Directory" is offered to every role
/// but the seeker's (API 0.68.0). A role still being verified sees the page,
/// which says why it must wait; the API decides on every save.
bool mayListServices(User? user) =>
    user != null &&
    (user.memberships.isNotEmpty || user.accountRoles.any((r) => !r.isSeeker));

/// One page of the portal.
class PortalPage {
  const PortalPage({
    required this.id,
    required this.icon,
    required this.label,
    required this.open,
    this.external = false,
  });

  /// Stable, for keys: `portal-nav-$id`.
  final String id;
  final IconData icon;
  final String label;
  final void Function(BuildContext context) open;

  /// Opens the website in the browser, not a screen of the app.
  final bool external;
}

/// A heading of the portal's navigation with its pages.
class PortalGroup {
  const PortalGroup(this.label, this.icon, this.pages);

  final String label;
  final IconData icon;
  final List<PortalPage> pages;
}

const websiteGroupLabel = 'On the website';

/// The portal's pages under the website's headings (Leads, Listings,
/// Lettings, Documents, Business), listing only the pages the app has and
/// the person may use. What is offered comes from the dashboard; the API
/// checks every action again.
List<PortalGroup> portalGroups(Workspace work, User? user) {
  final books = contactBooks(work, user);
  final hasBooks = books.isNotEmpty;
  PortalPage page(
    String id,
    IconData icon,
    String label,
    String route, [
    Object? extra,
  ]) => PortalPage(
    id: id,
    icon: icon,
    label: label,
    open: (context) => context.push(route, extra: extra),
  );

  PortalPage web(String id, String label, String path) => PortalPage(
    id: 'web-$id',
    icon: Icons.open_in_new,
    label: label,
    external: true,
    open: (context) => AppScope.of(context).openLink(websiteUri(path)),
  );

  final groups = [
    PortalGroup('Leads', Icons.inbox_outlined, [
      page('inbox', Icons.inbox_outlined, 'Request inbox', Routes.inbox),
      page(
        'appointments',
        Icons.event_outlined,
        'Appointments',
        Routes.receivedAppointments,
      ),
      if (hasBooks) ...[
        page(
          'venue-bookings',
          Icons.meeting_room_outlined,
          'Hourly bookings',
          Routes.hostedVenueBookings,
          books,
        ),
        page(
          'contacts',
          Icons.contacts_outlined,
          'Contacts',
          Routes.contacts,
          books,
        ),
      ],
    ]),
    PortalGroup('Listings', Icons.home_work_outlined, [
      if (work.organisations.any((o) => o.kind == 'DEVELOPER'))
        page(
          'developments',
          Icons.domain_outlined,
          'Development projects',
          Routes.myDevelopments,
        ),
      if (work.managesListings)
        page(
          'listings',
          Icons.home_work_outlined,
          'Your listings',
          Routes.myListings,
        ),
      if (work.statisticsOrganisations.isNotEmpty)
        page(
          'analytics',
          Icons.insights_outlined,
          'Listing analytics',
          Routes.statistics,
          work.statisticsOrganisations,
        ),
    ]),
    PortalGroup('Lettings', Icons.key_outlined, [
      if (hasBooks) ...[
        page(
          'applications',
          Icons.assignment_outlined,
          'Applications',
          Routes.receivedApplications,
          books,
        ),
        if (work.managesListings)
          page(
            'forms',
            Icons.dynamic_form_outlined,
            'Application forms',
            Routes.forms,
          ),
        page(
          'properties',
          Icons.apartment_outlined,
          'Properties and tenancies',
          Routes.properties,
          books,
        ),
        page(
          'maintenance',
          Icons.build_outlined,
          'Maintenance',
          Routes.maintenance,
          books,
        ),
        page(
          'inspections',
          Icons.fact_check_outlined,
          'Inspections',
          Routes.inspections,
          books,
        ),
      ],
    ]),
    PortalGroup('Documents', Icons.description_outlined, [
      if (work.createsLeases)
        page('leases', Icons.description_outlined, 'Leases', Routes.leases),
      if (work.organisations.any(
        (o) => o.canManageListings || o.canCreateLeases,
      ))
        page(
          'lease-templates',
          Icons.article_outlined,
          'Lease templates',
          Routes.leaseTemplates,
        ),
      if (work.managesListings)
        page(
          'agreements',
          Icons.send_outlined,
          'Agreements',
          Routes.agreements,
        ),
      page(
        'signing',
        Icons.draw_outlined,
        'Documents to sign',
        Routes.documentsToSign,
      ),
    ]),
    PortalGroup('Business', Icons.business_center_outlined, [
      if (hasBooks)
        page(
          'books',
          Icons.account_balance_wallet_outlined,
          'Books',
          Routes.books,
          books,
        ),
      if (work.organisations.any((o) => o.kind == 'SERVICE_PROVIDER'))
        page(
          'reviews',
          Icons.reviews_outlined,
          'Reviews',
          '${Routes.reviews}?tab=received',
        ),
      for (final o in work.teamsToManage)
        page(
          'team-${o.id}',
          Icons.groups_outlined,
          work.teamsToManage.length == 1 ? 'Your team' : 'Team: ${o.name}',
          Routes.team(o.id),
        ),
      if (mayListServices(user))
        page(
          'my-services',
          Icons.handyman_outlined,
          myServicesTitle,
          Routes.myServices,
        ),
      if (mayListServices(user))
        page(
          'my-profiles',
          Icons.image_outlined,
          myProfilesTitle,
          Routes.myProfiles,
        ),
      page(
        'verification',
        Icons.verified_user_outlined,
        'Role verification',
        Routes.verification,
      ),
      page(
        'subscription',
        Icons.workspace_premium_outlined,
        'Subscription',
        Routes.subscription,
      ),
      page('pricing', Icons.sell_outlined, 'Prices', Routes.pricing),
      if (work.receivesInvoices)
        page(
          'invoices',
          Icons.receipt_long_outlined,
          'Invoices',
          Routes.invoices,
        ),
    ]),
    // What the app does not do (FR-043): said plainly, with the page.
    PortalGroup(websiteGroupLabel, Icons.open_in_new, [
      if (hasBooks) ...[
        web('funnel', 'Lead funnel report', '/agent/requests/funnel'),
        web('pipeline', 'Contact pipeline board', '/agent/contacts/pipeline'),
        web('books-reports', 'Books reports', '/agent/books/reports'),
      ],
      if (work.statisticsOrganisations.isNotEmpty)
        web('analytics', 'Detailed listing reports', '/agent/analytics'),
      if (work.managesListings)
        web(
          'listing-extras',
          'Applications, fees and branch of a listing',
          '/agent/listings',
        ),
    ]),
  ];
  return [
    for (final g in groups)
      if (g.pages.isNotEmpty) g,
  ];
}

/// The portal's navigation as a drawer: the dashboard, then each heading
/// with its icon and pages, and a way back to the public app.
class PortalDrawer extends StatelessWidget {
  const PortalDrawer({super.key, required this.groups});

  final List<PortalGroup> groups;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    void go(void Function(BuildContext) open) {
      // Close the drawer, then open the page over the dashboard.
      Scaffold.of(context).closeDrawer();
      open(context);
    }

    return Drawer(
      key: const Key('portal-drawer'),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: Space.x3),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.x4,
                Space.x2,
                Space.x4,
                Space.x3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandLogo(height: 26),
                  const SizedBox(height: Space.x2),
                  Text(
                    'Professional portal',
                    style: text.titleSmall?.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
            ListTile(
              key: const Key('portal-nav-dashboard'),
              selected: true,
              selectedTileColor: c.primarySoft,
              selectedColor: c.primaryInk,
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('Dashboard'),
              onTap: () => Scaffold.of(context).closeDrawer(),
            ),
            for (final group in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.x4,
                  Space.x4,
                  Space.x4,
                  Space.x1,
                ),
                child: Semantics(
                  header: true,
                  child: Row(
                    children: [
                      Icon(group.icon, size: 18, color: c.subtle),
                      const SizedBox(width: Space.x2),
                      Expanded(
                        child: Text(
                          group.label.toUpperCase(),
                          style: text.labelMedium?.copyWith(
                            color: c.subtle,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              for (final page in group.pages)
                ListTile(
                  key: Key('portal-nav-${page.id}'),
                  leading: Icon(page.icon),
                  title: Text(page.label),
                  subtitle: page.external
                      ? const Text('Opens in your browser')
                      : null,
                  onTap: () => go(page.open),
                ),
            ],
            const Divider(height: Space.x6),
            ListTile(
              key: const Key('portal-nav-public'),
              leading: const Icon(Icons.travel_explore),
              title: const Text('Browse properties'),
              subtitle: const Text('The public app: search and directory'),
              onTap: () {
                Scaffold.of(context).closeDrawer();
                context.go(Routes.home);
              },
            ),
          ],
        ),
      ),
    );
  }
}
