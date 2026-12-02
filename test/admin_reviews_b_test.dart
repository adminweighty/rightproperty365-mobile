import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/admin/billing/packages_screens.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';
import 'package:rightproperty365/features/admin/reviews/listing_reports_data.dart';
import 'package:rightproperty365/features/admin/reviews/listing_reports_screen.dart';
import 'package:rightproperty365/features/admin/reviews/listing_reviews_data.dart';
import 'package:rightproperty365/features/admin/reviews/listing_reviews_screens.dart';
import 'package:rightproperty365/features/admin/reviews/provider_reviews_data.dart';
import 'package:rightproperty365/features/admin/reviews/provider_reviews_screen.dart';

import 'admin_pages_support.dart';

import 'package:http/http.dart' as http;

import 'support.dart' show TestServices, jsonResponse;
import 'work_test.dart' show bodyOf, failure, settle;

const _id = '11111111-2222-3333-4444-555555555555';

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
  ],
};

final reference = {
  'sets': {
    'deal_types': [
      {'code': 'rent', 'label': 'To rent'},
    ],
    'property_categories': [
      {'code': 'residential', 'label': 'Residential'},
      {'code': 'short-stay', 'label': 'Short stay'},
    ],
    'property_types': [
      {'code': 'house', 'label': 'House'},
    ],
    'price_periods': [
      {'code': 'month', 'label': 'per month'},
    ],
    'listing_features': [
      {'code': 'pool', 'label': 'Swimming pool'},
    ],
    'regions': <Object>[],
    'cities': [
      {'code': 'harare', 'label': 'Harare'},
    ],
    'suburbs': [
      {'code': 'avondale', 'label': 'Avondale'},
    ],
  },
};

Map<String, dynamic> queueItem({
  String id = 'l-1',
  String kind = 'NEW',
  String? revision,
  String? submitted = '2026-11-01T08:00:00Z',
  String title = 'Garden cottage',
  int pending = 0,
}) => {
  'id': id,
  'reference': 'RP-$id',
  'title': title,
  'status': 'PENDING_REVIEW',
  'revision_status': revision,
  'review_kind': kind,
  'country': {'code': 'ZW', 'name': 'Zimbabwe'},
  'submitted_at': submitted,
  'updated_at': '2026-11-02T08:00:00Z',
  'advertiser': {'type': 'agency', 'name': 'Sample Estates', 'verified': true},
  'photo_count': 3,
  'pending_photo_count': pending,
};

Map<String, dynamic> queuePage(
  List<Map<String, dynamic>> items, {
  int total = -1,
  int page = 1,
}) => {
  'items': items,
  'page': page,
  'page_size': 20,
  'total': total < 0 ? items.length : total,
  'total_pages': 1,
};

Map<String, dynamic> content({
  String title = 'Garden cottage',
  String category = 'residential',
  String? video,
  double? lat,
  String precision = 'EXACT',
  String period = 'month',
}) => {
  'title': title,
  'summary': 'Quiet and green',
  'description': '',
  'deal': 'rent',
  'category': category,
  'property_type': 'house',
  'price': {'amount': '1200.00', 'currency': 'USD'},
  'price_period': period,
  'country': 'ZW',
  'city': 'harare',
  'suburb': 'avondale',
  'city_name': null,
  'region_name': 'Harare Province',
  'bedrooms': 3,
  'bathrooms': 2,
  'floor_area': 1250,
  'land_area': 800.5,
  'features': ['pool', 'gym'],
  'max_guests': 4,
  'min_nights': 2,
  'youtube_video_id': video,
  'youtube_start_seconds': video == null ? null : 65,
  'latitude': lat,
  'longitude': lat == null ? null : 31.05,
  'location_precision': precision,
};

Map<String, dynamic> listingJson({
  String kind = 'NEW',
  List<String> decisions = const ['approve', 'request_changes', 'reject'],
  bool ready = false,
  String? quota = 'Their package is full.',
  bool edit = false,
  bool usage = true,
  List<Map<String, dynamic>>? photos,
}) => {
  'id': _id,
  'slug': 'garden-cottage',
  'reference': 'RP-100',
  'status': edit ? 'PUBLISHED' : 'PENDING_REVIEW',
  'status_label': edit ? 'Published' : 'Waiting for review',
  'public': edit,
  'review': {
    'submitted_at': '2026-11-01T08:00:00Z',
    'reviewed_at': null,
    'reason': null,
  },
  'pending_changes': edit
      ? {
          'status': 'PENDING_REVIEW',
          'status_label': 'Changes waiting',
          'reason': null,
          'submitted_at': null,
          'updated_at': '2026-11-01T08:00:00Z',
          'new_photos': 1,
        }
      : null,
  'content': edit
      ? content(
          title: 'Garden cottage (new)',
          category: 'short-stay',
          video: 'abcdefghijk',
          lat: -17.8,
          precision: 'APPROXIMATE',
        )
      : content(),
  'live': edit ? content(lat: -17.7) : null,
  'changes': edit
      ? [
          {'field': 'title', 'before': 'Garden cottage', 'after': 'New'},
          {
            'field': 'price',
            'before': {'amount': '1000', 'currency': 'USD'},
            'after': {'amount': '1200.00', 'currency': 'USD'},
          },
          {
            'field': 'features',
            'before': <String>[],
            'after': ['pool'],
          },
          {'field': 'youtube_video_id', 'before': null, 'after': 'abcdefghijk'},
          {'field': 'latitude', 'before': -17.7, 'after': -17.8},
          {'field': 'mystery', 'before': 1, 'after': 2},
        ]
      : [],
  'photo_changes': {'added': 1, 'alt_changed': 2},
  'photos':
      photos ??
      [
        {
          'id': 'ph-2',
          'position': 2,
          'alt': '',
          'width': 800,
          'height': 600,
          'status': 'PENDING_REVIEW',
          'url': '/v1/listing-photos/ph-2',
          'variants': <Object>[],
          'created_at': '2026-11-01T08:00:00Z',
        },
        {
          'id': 'ph-1',
          'position': 1,
          'alt': 'The garden',
          'width': 800,
          'height': 600,
          'status': 'APPROVED',
          'url': '/v1/listing-photos/ph-1',
          'variants': [
            {
              'size': 'large',
              'width': 800,
              'height': 600,
              'url': '/v1/listing-photos/ph-1/large',
            },
          ],
          'created_at': '2026-11-01T08:00:00Z',
        },
      ],
  'photo_limit': 20,
  'completeness': {
    'ready': ready,
    'missing': [
      {'field': 'description', 'message': 'Add a description.'},
    ],
  },
  'owner': {
    'type': 'organisation',
    'organisation_id': 'org-1',
    'agent_user_id': null,
  },
  'advertiser': {
    'type': 'agency',
    'name': 'Sample Estates',
    'verified': false,
    'agency': null,
    'agent': null,
    'display': {
      'name': 'Sample Estates Ltd',
      'role_label': 'Agency',
      'logo': null,
      'verified': true,
      'profile': null,
    },
  },
  'can_edit': false,
  'actions': <String>[],
  'published_at': null,
  'expires_at': null,
  'created_at': '2026-10-01T08:00:00Z',
  'updated_at': '2026-11-01T08:00:00Z',
  'timeline': [
    {
      'action': 'CREATED',
      'from_status': null,
      'to_status': 'DRAFT',
      'review_kind': null,
      'reason': null,
      'actor': 'ADVERTISER',
      'at': '2026-10-01T08:00:00Z',
    },
    {
      'action': 'CHANGES_REQUESTED',
      'from_status': 'PENDING_REVIEW',
      'to_status': 'CHANGES_REQUESTED',
      'review_kind': 'NEW',
      'reason': 'Add photos',
      'actor': 'REVIEWER',
      'at': '2026-10-15T08:00:00Z',
    },
  ],
  'package_usage': usage
      ? {
          'market': {
            'code': 'ZW',
            'name': 'Zimbabwe',
            'currency': 'USD',
            'minor_unit': 2,
          },
          'package': {
            'id': 'p-1',
            'code': 'STARTER',
            'name': 'Starter',
            'listing_limit': 10,
            'active': true,
          },
          'basis': 'ASSIGNED',
          'assignment': {
            'id': 'a-1',
            'starts_on': '2026-01-01',
            'ends_on': null,
            'source': 'ADMIN',
          },
          'scheduled': {
            'id': 'a-2',
            'package': {
              'id': 'p-2',
              'code': 'PRO',
              'name': 'Pro',
              'listing_limit': 50,
              'active': true,
            },
            'starts_on': '2027-01-01',
            'ends_on': null,
            'source': 'ADMIN',
          },
          'limit': 10,
          'used': 10,
          'remaining': 0,
          'at_limit': true,
          'over_limit': false,
          'over_by': 0,
          'grace_until': null,
          'message': 'At the limit',
        }
      : null,
  'quota_warning': quota,
  'review_kind': kind,
  'decisions': decisions,
  'flags': [
    {
      'code': 'POSSIBLE_DUPLICATE',
      'text': 'Looks like another listing',
      'other_reference': 'RP-99',
    },
    {'code': 'SHOUTING', 'text': 'Written in capitals'},
  ],
};

Map<String, dynamic> reportJson({
  String id = 'r-1',
  String status = 'OPEN',
  String reason = 'FRAUD',
  int open = 2,
  String? decidedBy,
}) => {
  'id': id,
  'listing': {
    'id': 'l-9',
    'slug': 'flat',
    'title': 'City flat',
    'reference': 'RP-9',
    'status': 'PUBLISHED',
    'market_code': 'ZW',
    'open_reports': open,
  },
  'reason': reason,
  'note': status == 'OPEN' ? 'Asked for a deposit by wire' : null,
  'reporter': 'visitor',
  'status': status,
  'created_at': '2026-11-01T08:00:00Z',
  'decided_by': decidedBy,
  'decided_at': status == 'OPEN' ? null : '2026-11-02T08:00:00Z',
  'decision_note': status == 'OPEN' ? null : 'Checked',
};

Map<String, dynamic> reviewJson({
  String id = 'rv-1',
  String status = 'PENDING',
  int reports = 0,
  Map<String, Object?>? can,
  bool reply = false,
}) => {
  'id': id,
  'rating': 4,
  'text': 'Fixed the geyser quickly.',
  'status': status,
  'reviewer': {
    'kind': 'CUSTOMER',
    'public_name': 'Chipo D.',
    'author_name': null,
    'user_id': 'u-7',
  },
  'created_at': '2026-11-01T08:00:00Z',
  'updated_at': null,
  'published_at': null,
  'reply': reply ? {'text': 'Thank you!', 'replied_at': null} : null,
  'reply_removed': null,
  'profile': {
    'id': 'pr-1',
    'kind': 'service-providers',
    'slug': 'fixit',
    'name': 'Fixit Plumbing',
  },
  'basis': {'kind': 'MAINTENANCE_REQUEST', 'id': 'm-1', 'reference': 'MR-1'},
  'reports': <Object>[],
  'open_reports': reports,
  'moderation': null,
  'can': can ?? {'actions': null},
};

Map<String, dynamic> reviewPage(
  List<Map<String, dynamic>> items, {
  int total = -1,
  int page = 1,
}) => {
  'items': items,
  'page': page,
  'page_size': 20,
  'total': total < 0 ? items.length : total,
  'counts': {'pending': 3, 'reported': 1},
};

void main() {
  setUp(forgetAdminCountries);

  group('listing review data', () {
    test('reads a queue item, with and without fields', () {
      final item = ListingQueueItem.fromJson(
        queueItem(kind: 'EDIT', revision: 'CHANGES_REQUESTED'),
      );
      expect(item.reference, 'RP-l-1');
      expect(item.countryName, 'Zimbabwe');
      expect(item.advertiser.verified, isTrue);
      expect(item.shownStatus, 'CHANGES_REQUESTED');
      final empty = ListingQueueItem.fromJson(const {});
      expect(empty.id, '');
      expect(empty.reviewKind, isNull);
      expect(empty.shownStatus, '');
      expect(empty.advertiser.name, '');
    });

    test('reads a full listing and an empty one', () {
      final l = AdminListing.fromJson(listingJson(edit: true, kind: 'EDIT'));
      expect(l.isEdit, isTrue);
      expect(l.badge, ('Changes waiting', Tone.info));
      expect(l.photos.first.id, 'ph-1');
      expect(l.photos.first.largeUrl, '/v1/listing-photos/ph-1/large');
      expect(l.photos.last.waiting, isTrue);
      expect(l.flags.first.line, 'Looks like another listing (see RP-99)');
      expect(l.flags.last.line, 'Written in capitals');
      expect(l.timeline.first.action, 'CHANGES_REQUESTED');
      expect(l.timeline.first.actorText, 'Reviewer');
      expect(l.timeline.last.actorText, 'Advertiser');
      expect(l.advertiserName, 'Sample Estates Ltd');
      expect(l.advertiserVerified, isTrue);
      expect(l.packageUsage?.used, 10);
      expect(l.live?.latitude, -17.7);
      expect(l.content.isShortStay, isTrue);
      expect(l.missing, ['Add a description.']);
      final empty = AdminListing.fromJson(const {});
      expect(empty.content.title, '');
      expect(empty.content.features, isEmpty);
      expect(empty.content.locationPrecision, 'EXACT');
      expect(empty.decisions, isEmpty);
      expect(empty.ready, isTrue);
      expect(empty.badge, ('', Tone.neutral));
      expect(const TimelineEntry(action: 'X').actorText, 'System');
      final pending = PendingChanges.fromJson(const {'status': 'REJECTED'});
      expect(pending.statusLabel, 'Rejected');
    });

    test('describes values and labels', () {
      final labels = ListingLabels.fromReference(
        {'data': reference},
        countries: {'ZW': 'Zimbabwe'},
      );
      expect(labels.deals['rent'], 'To rent');
      expect(describeValue('title', null, labels), 'Not set');
      expect(describeValue('title', '', labels), 'Not set');
      expect(
        describeValue(
          'price',
          {'amount': '385000.00', 'currency': 'USD'},
          labels,
          period: 'month',
        ),
        'USD 385,000 per month',
      );
      expect(
        describeValue('price', {'amount': '5', 'currency': 'USD'}, labels),
        'USD 5',
      );
      expect(
        describeValue(
          'price',
          {'amount': '5', 'currency': 'USD'},
          labels,
          period: 'week',
        ),
        'USD 5 per week',
      );
      expect(describeValue('price', {'amount': null}, labels), 'Not set');
      expect(describeValue('price', 'odd', labels), 'Not set');
      expect(
        describeValue('features', ['pool', 'gym'], labels),
        'Swimming pool, gym',
      );
      expect(describeValue('features', <String>[], labels), 'None');
      expect(describeValue('deal', 'rent', labels), 'To rent');
      expect(describeValue('category', 'residential', labels), 'Residential');
      expect(describeValue('property_type', 'house', labels), 'House');
      expect(describeValue('price_period', 'month', labels), 'per month');
      expect(describeValue('country', 'ZW', labels), 'Zimbabwe');
      expect(describeValue('city', 'harare', labels), 'Harare');
      expect(describeValue('suburb', 'x', labels), 'x');
      expect(describeValue('floor_area', 1250, labels), '1,250 m²');
      expect(describeValue('land_area', 12.5, labels), '12.5 m²');
      expect(describeValue('land_area', 'big', labels), 'big');
      expect(
        describeValue('youtube_start_seconds', 0, labels),
        'From the start',
      );
      expect(describeValue('youtube_start_seconds', 3723, labels), '1:02:03');
      expect(describeValue('youtube_start_seconds', 'x', labels), 'x');
      expect(describeValue('min_nights', 1, labels), '1 night');
      expect(describeValue('min_nights', 3, labels), '3 nights');
      expect(describeValue('min_nights', 'x', labels), 'x');
      expect(describeValue('latitude', -17.8, labels), '-17.800000');
      expect(describeValue('longitude', 'x', labels), 'x');
      expect(
        describeValue('location_precision', 'APPROXIMATE', labels),
        'Approximate area (about 1 km)',
      );
      expect(describeValue('other', {'a': 1}, labels), '{"a":1}');
      expect(describeValue('other', 7, labels), '7');
      expect(ListingLabels.label(const {}, 3), '');
      expect(ListingLabels.fromReference(const {}).deals, isEmpty);
    });

    test('words for statuses, timeline and quotas', () {
      expect(listingStatusText('ODD'), 'ODD');
      expect(listingStatusTone('PENDING_REVIEW'), Tone.info);
      expect(listingStatusTone('EXPIRED'), Tone.warning);
      expect(listingStatusTone('REJECTED'), Tone.danger);
      expect(listingStatusTone('PUBLISHED'), Tone.success);
      expect(listingStatusTone('DRAFT'), Tone.neutral);
      expect(reviewKindBadge(null), isNull);
      for (final (action, kind, words) in [
        ('CREATED', null, 'Created'),
        ('SUBMITTED', 'EDIT', 'Changes sent for review'),
        ('SUBMITTED', 'NEW', 'Sent for review'),
        ('APPROVED', 'EDIT', 'Changes approved'),
        ('APPROVED', 'NEW', 'Approved and published'),
        ('CHANGES_REQUESTED', null, 'Changes requested'),
        ('REJECTED', 'EDIT', 'Changes not approved'),
        ('REJECTED', null, 'Rejected'),
        ('ARCHIVED', null, 'Archived'),
        ('RELISTED', null, 'Relisted'),
        ('EXPIRED', null, 'Expired'),
        ('PAUSED', null, 'Paused'),
        ('RESUMED', null, 'Resumed'),
        ('MARKED_SOLD', null, 'Marked as sold'),
        ('MARKED_LET', null, 'Marked as let'),
        ('CLOSED', null, 'Closed'),
        ('ODD', null, 'ODD'),
      ]) {
        expect(timelineText(action, kind), words);
      }
      expect(formatStart(65), '1:05');
      expect(startText(null), isNull);
      expect(startText(65), 'Starts at 1:05');
      expect(isYouTubeId('abcdefghijk'), isTrue);
      expect(isYouTubeId('short'), isFalse);
      expect(
        quotaReachedReviewerMessage({
          'used': 20,
          'limit': 20,
          'package': {'name': 'Starter'},
          'account': {'name': 'Sample Estates'},
        }),
        startsWith(
          'Sample Estates has used 20 of 20 published listings on the '
          'Starter package, so this listing cannot be approved now.',
        ),
      );
      expect(
        quotaReachedReviewerMessage({'used': 1, 'limit': 1}, advertiser: 'Al'),
        startsWith('Al has used 1 of 1 published listing on their package'),
      );
      expect(
        quotaReachedReviewerMessage(const {}),
        startsWith('The advertiser has used every published listing'),
      );
    });
  });

  group('reported listings data', () {
    test('reads reports and words', () {
      final r = ListingReport.fromJson(reportJson());
      expect(r.open, isTrue);
      expect(r.listing.statusWords, 'published');
      expect(r.note, 'Asked for a deposit by wire');
      final done = ListingReport.fromJson(
        reportJson(status: 'DISMISSED', decidedBy: 'Tariro'),
      );
      expect(done.decisionText, startsWith('Dismissed by Tariro on '));
      expect(done.decisionText, endsWith(': Checked'));
      final acted = ListingReport.fromJson(const {
        'status': 'ACTIONED',
        'listing': 'odd',
      });
      expect(acted.decisionText, 'Acted on by a moderator');
      expect(acted.listing.id, '');
      expect(reportReasonText('OTHER'), 'Something else');
      expect(reportReasonText('NEW'), 'NEW');
      expect(reportReasonTone('FRAUD'), Tone.danger);
      expect(reportReasonTone('OTHER'), Tone.warning);
    });
  });

  group('provider review data', () {
    test('reads reviews with their aliases', () {
      expect(ModeratedReview.fromJson('x'), isNull);
      expect(ModeratedReview.fromJson(const {'id': 'a'}), isNull);
      final bare = ModeratedReview.fromJson(const {
        'id': 'a',
        'stars': 9,
        'reviewer': {'name': 'Chipo Dube'},
        'author': {'name': 'Rudo', 'user_id': 'u-1'},
        'reply_removed': true,
        'basis_kind': 'ENQUIRY',
        'reports': [
          {'reason': 'Rude', 'at': '2026-11-01T08:00:00Z'},
          {'reason': 'Old', 'status': 'CLOSED'},
          {'id': 'no reason'},
        ],
        'can': {'publish': true, 'hide': false},
      })!;
      expect(bare.rating, 5);
      expect(bare.status, 'PUBLISHED');
      expect(bare.reviewerName, 'Chipo D.');
      expect(bare.authorName, 'Rudo');
      expect(bare.reviewerUserId, 'u-1');
      expect(bare.replyRemoved, isTrue);
      expect(bare.basisText, 'Enquiry');
      expect(bare.reports, hasLength(2));
      expect(bare.reportCount, 1);
      expect(bare.reports.first.createdAt, '2026-11-01T08:00:00Z');
      expect(bare.actions, ['PUBLISH']);
      expect(bare.statusText, 'Published');
      expect(bare.kindText, 'A customer');

      final listed = ModeratedReview.fromJson({
        ...reviewJson(),
        'reviewer_name': 'Org Ltd',
        'reviewer': {'kind': 'ORGANISATION'},
        'can': {
          'actions': ['REJECT', 'PUBLISH'],
        },
      })!;
      expect(listed.reviewerName, 'Org Ltd');
      expect(listed.actions, ['PUBLISH', 'REJECT']);
      expect(listed.kindText, 'An organisation');
      expect(listed.basisText, 'Maintenance request MR-1');

      ModeratedReview fallback(
        String status, {
        int reports = 0,
        bool reply = false,
      }) => ModeratedReview.fromJson(
        reviewJson(status: status, reports: reports, reply: reply),
      )!;
      expect(fallback('PENDING').actions, ['PUBLISH', 'REJECT']);
      expect(fallback('PUBLISHED').actions, ['HIDE']);
      expect(fallback('PUBLISHED', reports: 1).actions, ['PUBLISH', 'HIDE']);
      expect(fallback('HIDDEN', reply: true).actions, [
        'PUBLISH',
        'REMOVE_REPLY',
      ]);
      expect(fallback('REJECTED').actions, isEmpty);
      final owner = ModeratedReview.fromJson(const {
        'id': 'b',
        'rating': '2',
        'reviewer': {'kind': 'DIRECT_OWNER'},
        'basis': {'kind': 'OTHER'},
        'reply_removed': {'at': '2026-11-01T08:00:00Z', 'reason': 'Rude'},
      })!;
      expect(owner.kindText, 'A landlord');
      expect(owner.basisText, isNull);
      expect(owner.replyRemovedReason, 'Rude');
      expect(owner.reviewerName, 'A customer');
      expect(publicReviewerName('a@b.c'), 'A customer');
      expect(publicReviewerName('Chipo'), 'Chipo');
    });

    test('reads a page and the words', () {
      final page = ReviewPage.fromJson({
        'reviews': [reviewJson(), 'odd'],
        'total': 45,
        'page': 2,
        'page_size': 20,
        'queue_counts': {'pending': 3, 'odd': 'x'},
      });
      expect(page.items, hasLength(1));
      expect(page.totalPages, 3);
      expect(page.counts, {'PENDING': 3});
      final empty = ReviewPage.fromJson(const {});
      expect(empty.totalPages, 1);
      expect(empty.page, 1);
      expect(reviewStatusText('ODD_ONE'), 'Odd one');
      expect(reviewStatusTone('PENDING'), Tone.warning);
      expect(reviewStatusTone('PUBLISHED'), Tone.success);
      expect(reviewStatusTone('REJECTED'), Tone.danger);
      expect(reviewStatusTone('HIDDEN'), Tone.neutral);
      expect(moderationReasonProblem('PUBLISH', ''), isNull);
      expect(
        moderationReasonProblem('HIDE', ' '),
        'Give the reason. The reviewer is told it.',
      );
      expect(
        moderationReasonProblem('PUBLISH', 'x' * 501),
        'Use at most 500 characters.',
      );
      expect(reasonCounterWords('abc'), '3 of 500 characters');
      expect(
        reasonCounterWords('x' * 502),
        '502 of 500 characters: 2 too many',
      );
      expect(
        moderationDone('REMOVE_REPLY', 'PUBLISHED'),
        'left without its reply',
      );
    });
  });

  group('listing review queue', () {
    testWidgets('lists, filters, pages and opens a listing', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/listings': (req) {
          final q = req.url.queryParameters;
          if (q['q'] == 'nothing') return queuePage([]);
          if (q['page'] == '2') {
            return queuePage([queueItem(id: 'l-3')], total: 21, page: 2);
          }
          return {
            ...queuePage([
              queueItem(),
              queueItem(
                id: 'l-2',
                kind: 'EDIT',
                revision: 'CHANGES_REQUESTED',
                submitted: null,
                title: '',
                pending: 2,
              ),
            ], total: 21),
            'total_pages': 2,
          };
        },
        'GET /v1/admin/listings/l-1': (_) => {'listing': listingJson()},
      });
      await pumpAdmin(tester, test, const AdminListingReviewsScreen());

      expect(find.text('21 listings · page 1 of 2'), findsOneWidget);
      expect(find.byKey(const Key('listing-review-l-1')), findsOneWidget);
      expect(find.text('New listing'), findsOneWidget);
      expect(find.text('Changes to public listing'), findsNothing);
      expect(find.text('Changes to a public listing'), findsOneWidget);
      expect(find.text('Changes requested'), findsOneWidget);
      expect(find.text('Untitled listing'), findsOneWidget);
      expect(find.text('Reference RP-l-1'), findsOneWidget);
      expect(find.text('Sample Estates (Verified)'), findsNWidgets(2));
      expect(find.text('3 photos, 2 waiting for review'), findsOneWidget);
      expect(find.textContaining('Updated '), findsOneWidget);
      final first = sent(test, 'GET', '/v1/admin/listings').first;
      expect(first.url.queryParameters, {
        'page_size': '20',
        'status': 'PENDING_REVIEW',
      });

      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/listings',
        ).last.url.queryParameters['page'],
        '2',
      );

      // Filters.
      await tapShown(tester, find.byKey(const Key('listing-status')));
      await tester.tap(find.text('Rejected').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('listing-kind')));
      await tester.tap(find.text('New listings').last);
      await settle(tester);
      await tapShown(tester, find.text('Any country'));
      await tester.tap(find.text('Zimbabwe').last);
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('listing-search')),
        ' nothing ',
      );
      await tapShown(tester, find.byKey(const Key('listing-filter')));
      expect(sent(test, 'GET', '/v1/admin/listings').last.url.queryParameters, {
        'page_size': '20',
        'status': 'REJECTED',
        'kind': 'NEW',
        'country': 'ZW',
        'q': 'nothing',
      });
      expect(find.text('No listings match those filters'), findsOneWidget);
      await tapShown(tester, find.text('Clear filters'));
      expect(sent(test, 'GET', '/v1/admin/listings').last.url.queryParameters, {
        'page_size': '20',
        'status': 'REJECTED',
      });

      await tapShown(tester, find.byKey(const Key('listing-review-l-1')));
      expect(find.byType(AdminListingReviewScreen), findsOneWidget);
      final before = sent(test, 'GET', '/v1/admin/listings').length;
      await goBack(tester);
      expect(sent(test, 'GET', '/v1/admin/listings').length, before + 1);
    });

    testWidgets('empty states by status, an error and no role', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/listings': (_) =>
            fail ? failure(500, 'BOOM') : queuePage([]),
      });
      await pumpAdmin(tester, test, const AdminListingReviewsScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('No listings are waiting for review'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('listing-status')));
      await tester.tap(find.text('Changes requested').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('listing-filter')));
      expect(find.text('No listings are changes requested'), findsOneWidget);

      final denied = await adminSignedIn(
        {
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/listings': (_) => failure(403, 'FORBIDDEN'),
        },
        roles: ['SUPPORT'],
      );
      await pumpAdmin(
        tester,
        denied,
        AdminListingReviewsScreen(key: UniqueKey()),
      );
      expect(find.text('Your role does not review listings'), findsOneWidget);
    });
  });

  group('listing review detail', () {
    Future<TestServices> pumpDetail(
      WidgetTester tester,
      Map<String, Object Function(http.Request)> extra, {
      Map<String, dynamic>? listing,
      double textScale = 1,
    }) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/reference': (_) => reference,
        'GET /v1/admin/listings/$_id': (_) => {
          'listing': listing ?? listingJson(),
        },
        ...extra,
      });
      await pumpAdmin(
        tester,
        test,
        const AdminListingReviewScreen(id: _id),
        textScale: textScale,
      );
      return test;
    }

    testWidgets('shows a new listing and approves it', (tester) async {
      final test = await pumpDetail(tester, {
        'POST /v1/admin/listings/$_id/approve': (_) => {
          'listing': listingJson(decisions: [], quota: null),
        },
      });
      expect(find.text('New listing'), findsOneWidget);
      expect(find.text('Waiting for review'), findsNWidgets(2));
      expect(find.text('Reference RP-100'), findsOneWidget);
      expect(find.text('Garden cottage'), findsNWidgets(2));
      expect(
        find.textContaining('Sample Estates Ltd (Verified) · Submitted'),
        findsOneWidget,
      );
      expect(find.text('Worth a closer look'), findsOneWidget);
      expect(
        find.textContaining('Looks like another listing (see RP-99)'),
        findsOneWidget,
      );
      expect(find.text('How it will look'), findsOneWidget);
      expect(find.byKey(const Key('listing-changes')), findsNothing);
      expect(find.text('USD 1,200 per month'), findsOneWidget);
      expect(
        find.text('Avondale, Harare, Harare Province, Zimbabwe'),
        findsOneWidget,
      );
      expect(
        find.text('3 bedrooms · 2 bathrooms · 1,250 m² floor · 800.5 m² land'),
        findsOneWidget,
      );
      expect(find.text('Not on the map.'), findsOneWidget);
      expect(find.text('No description yet.'), findsOneWidget);
      expect(find.text('Swimming pool'), findsOneWidget);
      expect(find.text('gym'), findsOneWidget);
      expect(find.text('To rent'), findsOneWidget);
      expect(find.byKey(const Key('photo-ph-2')), findsOneWidget);
      expect(find.text('Not complete:'), findsOneWidget);
      expect(find.text('• Add a description.'), findsOneWidget);
      expect(find.text('Zimbabwe · Starter package'), findsOneWidget);
      expect(
        find.text('10 of 10 active listings used · None left'),
        findsOneWidget,
      );
      expect(find.text('Package full'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(
        find.text('Changes requested · Changes requested'),
        findsOneWidget,
      );
      expect(find.text('Add photos'), findsOneWidget);
      expect(find.text('Created · Draft'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('decide-approve')));
      expect(find.text('Approve this listing?'), findsOneWidget);
      expect(
        find.textContaining('published for 90 days from now'),
        findsOneWidget,
      );
      expect(find.text('Their package is full.'), findsNWidgets(2));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        sent(test, 'POST', '/v1/admin/listings/$_id/approve'),
        hasLength(1),
      );
      expect(find.text('Approved.'), findsOneWidget);
      expect(
        find.text('Nothing is waiting for a decision on this listing.'),
        findsOneWidget,
      );

      await tapShown(tester, find.byKey(const Key('listing-package')));
      expect(find.byType(AdminAccountPackageScreen), findsOneWidget);
    });

    testWidgets('approval refused: package full, or changed meanwhile', (
      tester,
    ) async {
      var full = true;
      final test = await pumpDetail(tester, {
        'POST /v1/admin/listings/$_id/approve': (_) => full
            ? jsonResponse(409, {
                'error': {
                  'code': 'LISTING_QUOTA_REACHED',
                  'message': 'Full',
                  'details': {
                    'used': 20,
                    'limit': 20,
                    'package': {'name': 'Starter'},
                    'market_code': 'ZW',
                  },
                },
              })
            : failure(409, 'LISTING_CHANGED'),
      });
      await tapShown(tester, find.byKey(const Key('decide-approve')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.textContaining(
          'Sample Estates Ltd has used 20 of 20 published listings on the '
          'Starter package',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'GET', '/v1/admin/listings/$_id'), hasLength(2));

      full = false;
      await tapShown(tester, find.byKey(const Key('decide-approve')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'API says LISTING_CHANGED The listing has been loaded again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('requests changes and checks the reason', (tester) async {
      final test = await pumpDetail(tester, {
        'POST /v1/admin/listings/$_id/request-changes': (_) => {
          'listing': listingJson(),
        },
      });
      await tapShown(tester, find.byKey(const Key('decide-request_changes')));
      expect(find.text('Ask the advertiser for changes'), findsOneWidget);
      expect(find.text('Plain text, up to 1000 characters.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'Write the reason. The advertiser sees it and it is emailed to them.',
        ),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'x' * 1001,
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text('Keep the reason to 1000 characters or fewer (it has 1001).'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        ' Add a floor plan ',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      final post = sent(
        test,
        'POST',
        '/v1/admin/listings/$_id/request-changes',
      ).single;
      expect(bodyOf(post), {'reason': 'Add a floor plan'});
      expect(
        find.text(
          'Changes were requested. The advertiser has been emailed the reason.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('rejects, with the refusals shown in the dialog', (
      tester,
    ) async {
      var answer = 0;
      final test = await pumpDetail(tester, {
        'POST /v1/admin/listings/$_id/reject': (_) => switch (answer++) {
          0 => failure(403, 'SELF_REVIEW_FORBIDDEN'),
          1 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'reason': 'Too vague.'},
          ),
          2 => failure(500, 'BOOM'),
          _ => {'listing': listingJson()},
        },
      });
      await tapShown(tester, find.byKey(const Key('decide-reject')));
      expect(find.text('Reject this listing?'), findsOneWidget);
      expect(
        find.textContaining('A rejected listing cannot be changed'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Spam');
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          "You can't review a listing from your own organisation. Another "
          'reviewer must decide it.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Too vague.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        sent(test, 'POST', '/v1/admin/listings/$_id/reject'),
        hasLength(4),
      );
      expect(
        find.text('Rejected. The advertiser has been emailed the reason.'),
        findsOneWidget,
      );
    });

    testWidgets('shows the changes to a public listing', (tester) async {
      final test = await pumpDetail(
        tester,
        const {},
        listing: listingJson(
          kind: 'EDIT',
          edit: true,
          ready: true,
          quota: null,
          photos: [],
        ),
      );
      expect(find.text('Changes to a public listing'), findsOneWidget);
      expect(find.text('Changes waiting'), findsOneWidget);
      expect(find.text('What changes'), findsOneWidget);
      expect(find.text('How it will look after approval'), findsOneWidget);
      expect(find.byKey(const Key('change-title')), findsOneWidget);
      expect(find.text('USD 1,000 per month'), findsOneWidget);
      expect(find.text('USD 1,200 per month'), findsNWidgets(2));
      expect(find.text('None'), findsOneWidget);
      expect(find.text('mystery'), findsOneWidget);
      expect(find.text('Video tour'), findsNWidgets(2));
      expect(find.text('No video'), findsOneWidget);
      expect(find.text('Video abcdefghijk · Starts at 1:05'), findsNWidgets(2));
      expect(find.text('Location on the map'), findsOneWidget);
      expect(find.text('-17.700000, 31.050000'), findsOneWidget);
      expect(find.text('-17.80, 31.05'), findsOneWidget);
      expect(
        find.text('1 new photo · 2 photo descriptions changed'),
        findsOneWidget,
      );
      expect(find.text('No photo yet'), findsOneWidget);
      expect(find.text('Sleeps 4'), findsNothing);
      expect(find.textContaining('Sleeps 4 · 3 bedrooms'), findsOneWidget);
      expect(find.textContaining('2 nights minimum'), findsOneWidget);
      expect(
        find.text(
          'On the map at -17.800000, 31.050000, shown as: approximate area '
          '(about 1 km).',
        ),
        findsOneWidget,
      );
      expect(find.text('Not complete:'), findsNothing);
      expect(find.text('Package full'), findsNothing);

      await tapShown(tester, find.byKey(const Key('watch-Proposed')));
      await tapShown(tester, find.byKey(const Key('osm-Public now')));
      expect(
        test.opened.map((u) => '$u'),
        containsAll([
          'https://www.youtube.com/watch?v=abcdefghijk&t=65s',
          'https://www.openstreetmap.org/?mlat=-17.700000&mlon=31.050000'
              '#map=16/-17.700000/31.050000',
        ]),
      );
    });

    testWidgets('approval refused: no pricing package; an unlimited one', (
      tester,
    ) async {
      final test = await pumpDetail(
        tester,
        {
          'POST /v1/admin/listings/$_id/approve': (_) => jsonResponse(409, {
            'error': {
              'code': 'LISTING_PACKAGE_REQUIRED',
              'message': 'No package',
              'details': {
                'market_code': 'ZW',
                'account': {
                  'kind': 'ORGANISATION',
                  'id': 'org-1',
                  'name': 'Sunrise Realty',
                },
              },
            },
          }),
        },
        listing: {
          ...listingJson(),
          'package_usage': {
            'market': {'code': 'ZW', 'name': 'Zimbabwe'},
            'basis': 'ASSIGNED',
            'package': {
              'id': 'p-u',
              'code': 'UNLIMITED',
              'name': 'Unlimited',
              'unlimited': true,
            },
            'limit': null,
            'used': 30,
          },
        },
      );
      expect(
        find.text(
          '30 active listings. The Unlimited package has no listing limit.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('decide-approve')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.textContaining(
          'Sunrise Realty has no pricing package in force, so this listing '
          'cannot be approved now.',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'GET', '/v1/admin/listings/$_id'), hasLength(2));
    });

    testWidgets('a public cover photo is shown', (tester) async {
      await pumpDetail(
        tester,
        const {},
        listing: {
          ...listingJson(),
          'public': true,
          'review_kind': null,
          'package_usage': {
            'market': {'code': 'ZW', 'name': 'Zimbabwe'},
            'basis': 'NONE',
            'limit': null,
            'used': 2,
          },
          'owner': {'type': 'direct_owner'},
        },
      );
      expect(find.byKey(const Key('listing-cover')), findsOneWidget);
      expect(find.text('New listing'), findsNothing);
      expect(
        find.text(
          '2 active listings. No listing limit applies in this country.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('listing-package')), findsNothing);
    });

    testWidgets('not found, no role, an error, and 200% text', (tester) async {
      var answer = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/reference': (_) => failure(500, 'BOOM'),
        'GET /v1/admin/listings/$_id': (_) => switch (answer++) {
          0 => failure(404, 'NOT_FOUND'),
          1 => failure(403, 'FORBIDDEN'),
          2 => failure(500, 'BOOM'),
          _ => {'listing': listingJson(kind: 'EDIT', edit: true)},
        },
      });
      await pumpAdmin(tester, test, const AdminListingReviewScreen(id: _id));
      expect(find.text('We could not find that listing'), findsOneWidget);
      expect(find.text('Back to listing reviews'), findsOneWidget);
      await pumpAdmin(
        tester,
        test,
        AdminListingReviewScreen(key: UniqueKey(), id: _id),
      );
      expect(find.text('Your role does not review listings'), findsOneWidget);
      await pumpAdmin(
        tester,
        test,
        AdminListingReviewScreen(key: UniqueKey(), id: _id),
        textScale: 2,
      );
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('What changes'), findsOneWidget);
      // Codes stay codes without the reference data.
      await tester.scrollUntilVisible(find.text('rent'), 300);
      expect(find.text('rent'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('reported listings', () {
    testWidgets('lists by status, pages and opens the listing', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/listing-reports': (req) {
            final status = req.url.queryParameters['status'];
            if (status == 'DISMISSED') {
              return {
                'items': <Object>[],
                'total': 0,
                'page': 1,
                'page_size': 20,
              };
            }
            return {
              'items': [
                if (status != 'ACTIONED') reportJson(),
                reportJson(
                  id: 'r-2',
                  status: 'ACTIONED',
                  reason: 'ODD',
                  open: 1,
                ),
              ],
              'total': 25,
              'page': 1,
              'page_size': 20,
            };
          },
          'GET /v1/admin/listings/l-9': (_) => {'listing': listingJson()},
        },
        roles: ['MODERATOR'],
      );
      await pumpAdmin(tester, test, const AdminListingReportsScreen());
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/listing-reports',
        ).first.url.queryParameters,
        {'page': '1', 'status': 'OPEN'},
      );
      expect(find.text('Looks like a scam'), findsOneWidget);
      expect(find.text('2 open reports'), findsOneWidget);
      expect(find.text('ODD'), findsOneWidget);
      expect(find.text('(RP-9, ZW, published)'), findsNWidgets(2));
      expect(find.text('“Asked for a deposit by wire”'), findsOneWidget);
      expect(find.textContaining('· by a visitor'), findsNWidgets(2));
      expect(
        find.textContaining('Acted on by a moderator on '),
        findsOneWidget,
      );
      expect(find.byKey(const Key('dismiss-r-2')), findsNothing);
      expect(find.byKey(const Key('page-next')), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(
        sent(test, 'GET', '/v1/admin/listing-reports').last.url.queryParameters,
        {'page': '2', 'status': 'OPEN'},
      );
      await tapShown(tester, find.byKey(const Key('report-status-ACTIONED')));
      expect(
        sent(test, 'GET', '/v1/admin/listing-reports').last.url.queryParameters,
        {'page': '1', 'status': 'ACTIONED'},
      );
      await tapShown(tester, find.byKey(const Key('report-status-all')));
      expect(
        sent(test, 'GET', '/v1/admin/listing-reports').last.url.queryParameters,
        {'page': '1'},
      );
      await tapShown(tester, find.byKey(const Key('report-status-DISMISSED')));
      expect(find.text('No reports here'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('report-status-OPEN')));
      await tapShown(tester, find.text('City flat').first);
      expect(find.byType(AdminListingReviewScreen), findsOneWidget);
    });

    testWidgets('dismisses, warns and takes a listing down', (tester) async {
      var warn = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/listing-reports': (_) => {
          'items': [reportJson()],
          'total': 1,
          'page': 1,
          'page_size': 20,
        },
        'POST /v1/admin/listing-reports/r-1/dismiss': (_) => {
          'report': reportJson(status: 'DISMISSED'),
        },
        'POST /v1/admin/listing-reports/r-1/warn': (_) => switch (warn++) {
          0 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'message': 'Write a message.'},
          ),
          1 => failure(409, 'ALREADY_DECIDED'),
          _ => {'report': reportJson(status: 'ACTIONED')},
        },
        'POST /v1/admin/listing-reports/r-1/unpublish': (_) => {'report': null},
      });
      await pumpAdmin(tester, test, const AdminListingReportsScreen());

      await tapShown(tester, find.byKey(const Key('dismiss-r-1')));
      expect(find.text('Dismiss this report?'), findsOneWidget);
      expect(find.text('Why (kept with the report)'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/listing-reports/r-1/dismiss').single,
        ),
        {'note': ''},
      );
      expect(find.text('Report dismissed.'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('warn-r-1')));
      expect(find.text('Message to the advertiser'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        ' Fix it ',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Write a message.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('API says ALREADY_DECIDED'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/listing-reports/r-1/warn').last),
        {'message': 'Fix it'},
      );
      expect(find.text('The advertiser of RP-9 was warned.'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('unpublish-r-1')));
      expect(find.text('Take the listing down?'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Scam');
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/listing-reports/r-1/unpublish').single,
        ),
        {'reason': 'Scam'},
      );
      expect(
        find.text('RP-9 is taken down. The advertiser was told why.'),
        findsOneWidget,
      );

      // Cancel sends nothing.
      await tapShown(tester, find.byKey(const Key('dismiss-r-1')));
      await tapShown(tester, find.byKey(const Key('dialog-cancel')));
      expect(
        sent(test, 'POST', '/v1/admin/listing-reports/r-1/dismiss'),
        hasLength(1),
      );
    });

    testWidgets('no access without the role; 200% text', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/listing-reports': (_) => {
            'items': [reportJson()],
            'total': 1,
            'page': 1,
            'page_size': 20,
          },
        },
        roles: ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminListingReportsScreen());
      expect(
        find.text('You do not have access to the reported listings'),
        findsOneWidget,
      );
      expect(
        find.text(
          'It is for Super Administrators, Platform Administrators, '
          'Moderators and Market Administrators.',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'GET', '/v1/admin/listing-reports'), isEmpty);

      final ok = await adminSignedIn(
        {
          'GET /v1/admin/listing-reports': (_) => {
            'items': [reportJson()],
            'total': 1,
            'page': 1,
            'page_size': 20,
          },
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpAdmin(
        tester,
        ok,
        AdminListingReportsScreen(key: UniqueKey()),
        textScale: 2,
      );
      expect(find.byKey(const Key('report-r-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('provider reviews', () {
    testWidgets('queues, counts, reports and filters', (tester) async {
      var detail = 0;
      final test = await adminSignedIn(
        {
          'GET /v1/admin/reviews': (req) {
            final q = req.url.queryParameters;
            if (q['reported'] == 'true') {
              return reviewPage([
                {
                  ...reviewJson(id: 'rv-2', status: 'PUBLISHED', reports: 2),
                  'moderation': {
                    'reason': 'Kept',
                    'at': '2026-11-03T08:00:00Z',
                    'by': {'name': 'Tariro'},
                  },
                  'reply_removed': {'at': null, 'reason': null},
                  'profile': null,
                  'reviewer': {
                    'kind': 'ORGANISATION',
                    'public_name': 'Org Ltd',
                    'author_name': 'Rudo',
                    'user_id': 'u-9',
                  },
                  'published_at': '2026-11-02T08:00:00Z',
                },
              ]);
            }
            if (q['view'] == 'all') return reviewPage([], total: 0);
            return reviewPage([reviewJson(reply: true)], total: 45);
          },
          'GET /v1/admin/reviews/rv-2': (_) => detail++ == 0
              ? failure(500, 'BOOM')
              : {
                  'review': {
                    ...reviewJson(id: 'rv-2'),
                    'reports': [
                      {
                        'id': 'rp-1',
                        'reason': 'Fake review',
                        'status': 'OPEN',
                        'created_at': '2026-11-02T08:00:00Z',
                      },
                      {'id': 'rp-2', 'reason': 'Old', 'status': 'DISMISSED'},
                    ],
                  },
                },
        },
        roles: ['MODERATOR'],
      );
      await pumpAdmin(tester, test, const AdminProviderReviewsScreen());

      expect(sent(test, 'GET', '/v1/admin/reviews').first.url.queryParameters, {
        'view': 'queue',
        'status': 'PENDING',
        'page': '1',
        'page_size': '20',
      });
      expect(find.text('New (3)'), findsOneWidget);
      expect(find.text('Reported (1)'), findsOneWidget);
      expect(find.text('45 reviews, page 1 of 3'), findsOneWidget);
      expect(find.text('Chipo D.'), findsOneWidget);
      expect(find.text('Waiting to be checked'), findsOneWidget);
      expect(find.text('Fixed the geyser quickly.'), findsOneWidget);
      expect(find.byKey(const Key('profile-rv-1')), findsOneWidget);
      expect(
        find.textContaining('Maintenance request MR-1 · written'),
        findsOneWidget,
      );
      expect(find.text('A customer (account u-7)'), findsOneWidget);
      expect(find.text('Reply from Fixit Plumbing'), findsOneWidget);
      expect(find.byKey(const Key('publish-rv-1')), findsOneWidget);
      expect(find.byKey(const Key('reject-rv-1')), findsOneWidget);
      expect(find.byKey(const Key('remove_reply-rv-1')), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('profile-rv-1')));
      expect(
        test.opened.last.toString(),
        endsWith('/directory/service-providers/fixit'),
      );

      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(
        sent(test, 'GET', '/v1/admin/reviews').last.url.queryParameters['page'],
        '2',
      );

      await tapShown(tester, find.byKey(const Key('review-queue-REPORTED')));
      expect(sent(test, 'GET', '/v1/admin/reviews').last.url.queryParameters, {
        'view': 'queue',
        'reported': 'true',
        'page': '1',
        'page_size': '20',
      });
      expect(find.text('Org Ltd'), findsOneWidget);
      expect(
        find.text('About a profile that no longer exists'),
        findsOneWidget,
      );
      expect(
        find.text('An organisation, written by Rudo (account u-9)'),
        findsOneWidget,
      );
      expect(find.textContaining('Last decision by Tariro, '), findsOneWidget);
      expect(find.text('The provider’s reply was removed.'), findsOneWidget);
      expect(find.text('2 open reports'), findsOneWidget);
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('reports-retry-rv-2')));
      expect(find.textContaining('“Fake review”, '), findsOneWidget);
      expect(find.textContaining('Old'), findsNothing);
      expect(find.text('Keep published'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('review-status-REPORTED')));
      await tester.tap(find.text('Hidden').last);
      await settle(tester);
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/reviews',
        ).last.url.queryParameters['status'],
        'HIDDEN',
      );

      await tapShown(tester, find.byKey(const Key('review-queue-ALL')));
      expect(
        sent(test, 'GET', '/v1/admin/reviews').last.url.queryParameters['view'],
        'all',
      );
      expect(find.text('No reviews here'), findsOneWidget);
      expect(find.text('Try another status.'), findsOneWidget);
    });

    testWidgets('publishes, hides and handles refusals', (tester) async {
      var hide = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/reviews': (_) => reviewPage([
          reviewJson(),
          reviewJson(id: 'rv-3', status: 'PUBLISHED'),
          reviewJson(id: 'rv-4', status: 'REJECTED'),
        ]),
        'POST /v1/admin/reviews/rv-1/publish': (_) => {
          'review': reviewJson(status: 'PUBLISHED'),
        },
        'POST /v1/admin/reviews/rv-1/reject': (_) => {'odd': true},
        'POST /v1/admin/reviews/rv-3/hide': (_) => switch (hide++) {
          0 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'reason': 'Say more.'},
          ),
          1 => failure(500, 'BOOM'),
          2 => failure(409, 'CHANGED'),
          _ => reviewJson(id: 'rv-3', status: 'HIDDEN'),
        },
      });
      await pumpAdmin(tester, test, const AdminProviderReviewsScreen());
      expect(find.text('Nothing to decide on this review.'), findsOneWidget);

      // Publish without a reason sends an empty body.
      await tapShown(tester, find.byKey(const Key('publish-rv-1')));
      expect(find.text('Publish?'), findsOneWidget);
      expect(
        find.textContaining("It appears on the provider's profile"),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/reviews/rv-1/publish').single),
        isEmpty,
      );
      expect(find.text('The review by Chipo D. is published.'), findsOneWidget);

      // A malformed answer.
      await tester.enterText(find.byKey(const Key('reason-rv-1')), 'Spam');
      await tapShown(tester, find.byKey(const Key('reject-rv-1')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text('Something went wrong on our side. Please try again.'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('dialog-cancel')));

      // Hide needs a reason, at most 500 characters.
      await tapShown(tester, find.byKey(const Key('hide-rv-3')));
      expect(
        find.text('Give the reason. The reviewer is told it.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      await tester.enterText(find.byKey(const Key('reason-rv-3')), 'x' * 501);
      await settle(tester);
      expect(
        find.textContaining('501 of 500 characters: 1 too many'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('hide-rv-3')));
      expect(find.text('Use at most 500 characters.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reason-rv-3')), ' Rude ');
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('hide-rv-3')));
      expect(find.text('Hide?'), findsOneWidget);
      expect(find.text('Reason: Rude'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Say more.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('hide-rv-3')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'Another moderator already changed this review. The queue has been '
          'refreshed.',
        ),
        findsOneWidget,
      );
      expect(bodyOf(sent(test, 'POST', '/v1/admin/reviews/rv-3/hide').last), {
        'reason': 'Rude',
      });
    });

    testWidgets('empty states, an error, no role and 200% text', (
      tester,
    ) async {
      var answer = 0;
      final test = await adminSignedIn(
        {
          'GET /v1/admin/reviews': (req) => switch (answer++) {
            0 => failure(500, 'BOOM'),
            1 => reviewPage([]),
            2 => reviewPage([], total: 30, page: 3),
            _ => reviewPage([reviewJson()]),
          },
        },
        roles: ['CONTENT_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminProviderReviewsScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('No new reviews to check'), findsOneWidget);
      expect(
        find.text('Nothing is waiting for you right now.'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('review-queue-REPORTED')));
      expect(find.text('There is no page 3 of these reviews'), findsOneWidget);
      await tapShown(tester, find.text('Go to page 1'));
      expect(find.text('Chipo D.'), findsOneWidget);

      final denied = await adminSignedIn({}, roles: ['SUPPORT']);
      await pumpAdmin(
        tester,
        denied,
        AdminProviderReviewsScreen(key: UniqueKey()),
      );
      expect(
        find.text('You do not have access to review moderation'),
        findsOneWidget,
      );

      final big = await adminSignedIn(
        {
          'GET /v1/admin/reviews': (_) =>
              reviewPage([reviewJson(reports: 1, reply: true)]),
          'GET /v1/admin/reviews/rv-1': (_) => {'review': reviewJson()},
        },
        roles: ['SUPER_ADMIN'],
      );
      await pumpAdmin(
        tester,
        big,
        AdminProviderReviewsScreen(key: UniqueKey()),
        textScale: 2,
      );
      expect(find.text('1 open report'), findsOneWidget);
      expect(find.text('No reported reviews'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
