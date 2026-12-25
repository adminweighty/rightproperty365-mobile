import 'package:material_ui/material_ui.dart';

import 'accounts/broadcasts_screen.dart';
import 'accounts/signing_oversight_screens.dart';
import 'accounts/users_screens.dart';
import 'billing/invoices_screens.dart';
import 'billing/packages_screens.dart';
import 'billing/payments_screen.dart';
import 'billing/placements_screen.dart';
import 'billing/plans_screens.dart';
import 'billing/subscriptions_screens.dart';
import 'billing/tax_rules_screens.dart';
import 'insights/analytics_screen.dart';
import 'insights/audit_screen.dart';
import 'insights/email_deliveries_screen.dart';
import 'insights/file_scans_screen.dart';
import 'insights/reports_screen.dart';
import 'kit/admin_widgets.dart' show pushAdmin;
import 'reviews/development_reviews_screens.dart';
import 'insights/notification_health_screen.dart';
import 'reviews/listing_reports_screen.dart';
import 'reviews/listing_reviews_screens.dart';
import 'reviews/provider_reviews_screen.dart';
import 'reviews/routing_exceptions_screen.dart';
import 'reviews/verifications_screens.dart';
import 'setup/lease_templates_screens.dart';
import 'setup/legal_screens.dart';
import 'setup/markets_screens.dart';
import 'setup/reference_screen.dart';

/// The administrator pages the app has, by [AdminPage.id]. Any other opens
/// on the website.
final Map<String, Widget Function()> nativeAdminPages = {
  'users': () => const AdminUsersScreen(),
  'notifications': () => const AdminBroadcastsScreen(),
  'leases': () => const AdminLeasesScreen(),
  'agreements': () => const AdminAgreementsScreen(),
  'subscriptions': () => const AdminSubscriptionsScreen(),
  'invoices': () => const AdminInvoicesScreen(),
  'payments': () => const AdminPaymentsScreen(),
  'subscription-plans': () => const AdminPlansScreen(),
  'packages': () => const AdminPackagesScreen(),
  'placements': () => const AdminPlacementsScreen(),
  'tax-rules': () => const AdminTaxRulesScreen(),
  'verifications': () => const AdminVerificationsScreen(),
  'listings': () => const AdminListingReviewsScreen(),
  'developments': () => const AdminDevelopmentReviewsScreen(),
  'listing-reports': () => const AdminListingReportsScreen(),
  'reviews': () => const AdminProviderReviewsScreen(),
  'routing-exceptions': () => const AdminRoutingExceptionsScreen(),
  'markets': () => const AdminMarketsScreen(),
  'reference': () => const AdminReferenceScreen(),
  'legal': () => const AdminLegalScreen(),
  'lease-templates': () => const AdminLeaseTemplatesScreen(),
  'reports': () => const AdminReportsScreen(),
  'analytics': () => const AdminAnalyticsScreen(),
  'email-deliveries': () => const AdminEmailDeliveriesScreen(),
  'file-scans': () => const AdminFileScansScreen(),
  'notification-health': () => const AdminNotificationHealthScreen(),
  'audit': () => const AdminAuditScreen(),
};

// Links between administrator pages.

Future<void> openAdminUser(BuildContext context, String id) =>
    pushAdmin(context, AdminUserScreen(userId: id));

Future<void> openAdminSubscription(BuildContext context, String id) =>
    pushAdmin(context, AdminSubscriptionScreen(id: id));

Future<void> openAdminSubscriptions(BuildContext context) =>
    pushAdmin(context, const AdminSubscriptionsScreen());

Future<void> openAdminPayments(BuildContext context) =>
    pushAdmin(context, const AdminPaymentsScreen());

Future<void> openAdminPlans(BuildContext context) =>
    pushAdmin(context, const AdminPlansScreen());

Future<void> openAdminPlan(BuildContext context, String id) =>
    pushAdmin(context, AdminPlanScreen(id: id));

Future<void> openAdminInvoices(
  BuildContext context, {
  String query = '',
  String tab = 'open',
}) => pushAdmin(
  context,
  AdminInvoicesScreen(initialQuery: query, initialTab: tab),
);

Future<void> openAdminInvoice(BuildContext context, String id) =>
    pushAdmin(context, AdminInvoiceScreen(id: id));

Future<void> openAdminNewInvoice(
  BuildContext context, {
  String? subscriptionId,
}) => pushAdmin(context, AdminNewInvoiceScreen(subscriptionId: subscriptionId));

/// One organisation's listing package, or a direct owner's.
Future<void> openAdminAccountPackage(
  BuildContext context, {
  required String id,
  required bool organisation,
}) => pushAdmin(
  context,
  AdminAccountPackageScreen(id: id, organisation: organisation),
);

/// One listing under review.
Future<void> openAdminListingReview(BuildContext context, String id) =>
    pushAdmin(context, AdminListingReviewScreen(id: id));

/// The audit log, optionally of one record.
Future<void> openAdminAudit(
  BuildContext context, {
  String? targetType,
  String? targetId,
}) => pushAdmin(
  context,
  AdminAuditScreen(targetType: targetType, targetId: targetId),
);
