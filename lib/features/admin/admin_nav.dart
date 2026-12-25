import 'package:material_ui/material_ui.dart';

import '../auth/data/auth_models.dart';

/// Platform roles (the API's codes).
abstract final class PlatformRole {
  static const superAdmin = 'SUPER_ADMIN';
  static const platformAdmin = 'PLATFORM_ADMIN';
  static const marketAdmin = 'MARKET_ADMIN';
  static const financeAdmin = 'FINANCE_ADMIN';
  static const contentAdmin = 'CONTENT_ADMIN';
  static const moderator = 'MODERATOR';
  static const support = 'SUPPORT';
}

/// Which roles may open each part (the website's `src/lib/api/auth.ts`;
/// the API checks again on every request).
abstract final class AdminRoles {
  static const developmentReview = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.moderator,
    PlatformRole.marketAdmin,
  ];
  static const listingReview = developmentReview;
  static const reviewModeration = [
    PlatformRole.superAdmin,
    PlatformRole.contentAdmin,
    PlatformRole.moderator,
  ];
  static const userRead = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.support,
  ];
  static const userManage = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
  ];

  /// Announcements to everybody on the app (API 0.65.0).
  static const broadcast = userManage;
  static const signingOversight = [
    PlatformRole.superAdmin,
    PlatformRole.support,
  ];
  static const subscriptionRead = [
    PlatformRole.superAdmin,
    PlatformRole.financeAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.support,
  ];

  /// Changes plans and the founding offer, and records, approves, rejects,
  /// cancels and refunds (PLATFORM_ADMIN since API 0.65.1 and 0.70.0).
  static const subscriptionManage = [
    PlatformRole.superAdmin,
    PlatformRole.financeAdmin,
    PlatformRole.platformAdmin,
  ];
  static const package = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.marketAdmin,
  ];
  static const placement = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.financeAdmin,
    PlatformRole.marketAdmin,
  ];
  static const taxRule = [PlatformRole.superAdmin, PlatformRole.financeAdmin];
  static const market = package;
  static const reference = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.contentAdmin,
    PlatformRole.marketAdmin,
  ];
  static const legal = [
    PlatformRole.superAdmin,
    PlatformRole.contentAdmin,
    PlatformRole.marketAdmin,
  ];
  static const leaseTemplate = [
    PlatformRole.superAdmin,
    PlatformRole.contentAdmin,
  ];
  static const report = [
    PlatformRole.superAdmin,
    PlatformRole.platformAdmin,
    PlatformRole.financeAdmin,
  ];
  static const analytics = package;
  static const emailDelivery = userRead;
  static const fileScan = userManage;
  static const audit = userManage;
  static const paymentRefund = subscriptionManage;
}

bool hasAnyRole(User? user, List<String>? roles) =>
    user != null &&
    user.platformRoles.isNotEmpty &&
    (roles == null || roles.any(user.platformRoles.contains));

/// One administrator page.
class AdminPage {
  const AdminPage(
    this.id,
    this.label,
    this.icon,
    this.webPath, [
    this.roles,
    this.inMenu = true,
  ]);

  /// Stable, for keys (`admin-nav-$id`) and the app route `/admin/$id`.
  final String id;
  final String label;
  final IconData icon;

  /// The website's page, opened while the app has no page of its own.
  final String webPath;

  /// Null: every administrator.
  final List<String>? roles;

  /// False: left out of the side menu, still listed under Tools (as on the
  /// website's administration home).
  final bool inMenu;
}

class AdminGroup {
  const AdminGroup(this.label, this.icon, this.pages);
  final String label;
  final IconData icon;
  final List<AdminPage> pages;
}

/// The administrator portal's pages, under the website's headings.
const adminGroups = [
  AdminGroup('Reviews', Icons.fact_check_outlined, [
    AdminPage(
      'verifications',
      'Verifications',
      Icons.verified_user_outlined,
      '/admin/verifications',
    ),
    AdminPage(
      'listings',
      'Listing reviews',
      Icons.home_work_outlined,
      '/admin/listings',
    ),
    AdminPage(
      'developments',
      'Development reviews',
      Icons.apartment_outlined,
      '/admin/developments',
      AdminRoles.developmentReview,
    ),
    AdminPage(
      'listing-reports',
      'Reported listings',
      Icons.flag_outlined,
      '/admin/listing-reports',
      AdminRoles.listingReview,
    ),
    AdminPage(
      'reviews',
      'Provider reviews',
      Icons.reviews_outlined,
      '/admin/reviews',
      AdminRoles.reviewModeration,
    ),
    AdminPage(
      'unanswered-requests',
      'Unanswered requests',
      Icons.hourglass_empty_outlined,
      '/admin/unanswered-requests',
      AdminRoles.userRead,
    ),
    AdminPage(
      'routing-exceptions',
      'Routing exceptions',
      Icons.alt_route,
      '/admin/routing-exceptions',
    ),
  ]),
  AdminGroup('Accounts', Icons.people_outline, [
    AdminPage(
      'users',
      'Accounts',
      Icons.person_search_outlined,
      '/admin/users',
      AdminRoles.userRead,
    ),
    AdminPage(
      'organisations',
      'Organisations',
      Icons.apartment_outlined,
      '/admin/organisations',
      AdminRoles.userRead,
    ),
    AdminPage(
      'deletion-requests',
      'Deletion requests',
      Icons.person_remove_outlined,
      '/admin/deletion-requests',
      AdminRoles.userRead,
    ),
    AdminPage(
      'notifications',
      'App notifications',
      Icons.campaign_outlined,
      '/admin/notifications',
      AdminRoles.broadcast,
    ),
    AdminPage(
      'leases',
      'All leases',
      Icons.description_outlined,
      '/admin/leases',
      AdminRoles.signingOversight,
    ),
    AdminPage(
      'agreements',
      'All agreements',
      Icons.handshake_outlined,
      '/admin/agreements',
      AdminRoles.signingOversight,
    ),
  ]),
  AdminGroup('Billing', Icons.payments_outlined, [
    AdminPage(
      'subscriptions',
      'Subscriptions',
      Icons.autorenew,
      '/admin/subscriptions',
      AdminRoles.subscriptionRead,
    ),
    AdminPage(
      'invoices',
      'Invoices',
      Icons.receipt_long_outlined,
      '/admin/invoices',
      AdminRoles.subscriptionRead,
    ),
    AdminPage(
      'payments',
      'Online payments',
      Icons.credit_card,
      '/admin/payments',
      AdminRoles.subscriptionRead,
    ),
    AdminPage(
      'subscription-plans',
      'Pricing packages',
      Icons.workspace_premium_outlined,
      '/admin/subscription-plans',
      AdminRoles.subscriptionRead,
    ),
    // Listing packages follow the pricing packages (API 0.63.0); this page
    // only gives one account a different limit, so it is off the menu.
    AdminPage(
      'packages',
      'Package overrides',
      Icons.inventory_2_outlined,
      '/admin/packages',
      AdminRoles.package,
      false,
    ),
    AdminPage(
      'placements',
      'Featured and sponsored',
      Icons.star_outline,
      '/admin/placements',
      AdminRoles.placement,
    ),
    AdminPage(
      'tax-rules',
      'Tax rules',
      Icons.percent,
      '/admin/tax-rules',
      AdminRoles.taxRule,
    ),
  ]),
  AdminGroup('Setup', Icons.tune, [
    AdminPage(
      'markets',
      'Countries',
      Icons.public,
      '/admin/markets',
      AdminRoles.market,
    ),
    AdminPage(
      'reference',
      'Reference data',
      Icons.list_alt,
      '/admin/reference',
      AdminRoles.reference,
    ),
    AdminPage(
      'legal',
      'Legal documents',
      Icons.gavel,
      '/admin/legal',
      AdminRoles.legal,
    ),
    AdminPage(
      'lease-templates',
      'Lease templates',
      Icons.article_outlined,
      '/admin/lease-templates',
      AdminRoles.leaseTemplate,
    ),
  ]),
  AdminGroup('Insights', Icons.insights_outlined, [
    AdminPage(
      'reports',
      'Reports',
      Icons.summarize_outlined,
      '/admin/reports',
      AdminRoles.report,
    ),
    AdminPage(
      'analytics',
      'Analytics',
      Icons.query_stats,
      '/admin/analytics',
      AdminRoles.analytics,
    ),
    AdminPage(
      'email-deliveries',
      'Email delivery',
      Icons.mark_email_read_outlined,
      '/admin/email-deliveries',
      AdminRoles.emailDelivery,
    ),
    AdminPage(
      'notification-health',
      'Notification health',
      Icons.notifications_active_outlined,
      '/admin/notification-health',
      [
        PlatformRole.superAdmin,
        PlatformRole.platformAdmin,
        PlatformRole.support,
      ],
    ),
    AdminPage(
      'file-scans',
      'Upload scanning',
      Icons.shield_outlined,
      '/admin/file-scans',
      AdminRoles.fileScan,
    ),
    AdminPage(
      'audit',
      'Audit log',
      Icons.history,
      '/admin/audit',
      AdminRoles.audit,
    ),
  ]),
];

/// The groups and pages [user] may open; empty groups are left out.
List<AdminGroup> adminGroupsFor(User? user) => [
  for (final g in adminGroups)
    if (g.pages.where((p) => hasAnyRole(user, p.roles)).toList()
        case final pages when pages.isNotEmpty)
      AdminGroup(g.label, g.icon, pages),
];
