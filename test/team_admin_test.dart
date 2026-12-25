import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/contacts/contacts_repository.dart';
import 'package:rightproperty365/features/contacts/contacts_screens.dart';
import 'package:rightproperty365/features/contacts/contacts_tools.dart';
import 'package:rightproperty365/features/contacts/contacts_tools_screens.dart';
import 'package:rightproperty365/features/team/team_admin_screens.dart';
import 'package:rightproperty365/features/team/team_screen.dart';

import 'contacts_test.dart' show body, contactJson, timeline;
import 'support.dart';
import 'tradesmen_test.dart' show pickInSheet, sent;
import 'work_test.dart' show bodyOf, failure, members, serve, settle;

const org = '/v1/agent/organisations/org-1';
const contacts = '$org/contacts';
const book = ContactBook(
  id: 'org-1',
  name: 'Sample Estates',
  canWrite: true,
  canExport: true,
);

Map<String, Object?> branch(String id, String name, {bool active = true}) => {
  'id': id,
  'name': name,
  'active': active,
  'created_at': '2026-12-01T08:00:00Z',
  'updated_at': '2026-12-01T08:00:00Z',
};

Map<String, Object?> joinRequest({String status = 'SUBMITTED'}) => {
  'id': 'j1',
  'role': 'AGENT',
  'role_label': 'Independent Agent',
  'membership_role': 'AGENT',
  'membership_role_label': 'Agent',
  'status': status,
  'status_label': status == 'SUBMITTED' ? 'Waiting for you' : 'Approved',
  'applicant': {
    'user_id': 'u9',
    'name': 'Chipo Banda',
    'email_masked': 'c•••@example.test',
  },
  'job_title': 'Sales agent',
  'document_count': 2,
  'submitted_at': '2026-12-20T08:00:00Z',
  'decision_reason': null,
  'decided_at': null,
  'can_decide': status == 'SUBMITTED',
};

void main() {
  group('branches', () {
    testWidgets('add, rename, archive and pin a member', (tester) async {
      final test = TestServices();
      var branches = <Map<String, Object?>>[];
      var pinned = <String, String>{};
      serve(test, {
        '$org/members'.get: (_) => members,
        '$org/branches'.get: (_) => {
          'items': branches,
          'member_branches': pinned,
        },
        'POST $org/branches': (r) {
          branches = [branch('b1', bodyOf(r)['name'] as String)];
          return jsonResponse(201, {'branch': branches.single});
        },
        'PATCH $org/branches/b1': (r) {
          final change = bodyOf(r);
          branches = [
            branch(
              'b1',
              change['name'] as String? ?? branches.single['name'] as String,
              active: change['active'] as bool? ?? true,
            ),
          ];
          return {'branch': branches.single};
        },
        'PUT $org/members/u-agent/branch': (r) {
          final to = bodyOf(r)['branch_id'] as String?;
          pinned = to == null ? {} : {'u-agent': to};
          return http.Response('', 204);
        },
      });
      await pumpInApp(
        tester,
        test,
        const BranchesScreen(organisationId: 'org-1'),
        size: const Size(390, 3200),
      );
      await settle(tester);
      expect(find.byKey(const Key('branches-empty')), findsOneWidget);

      await tester.tap(find.byKey(const Key('branch-add')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('branch-save')));
      await settle(tester);
      expect(find.text('Name the branch.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('branch-name')),
        'Harare North',
      );
      await tester.tap(find.byKey(const Key('branch-save')));
      await settle(tester);
      expect(find.text('Branch added.'), findsOneWidget);
      expect(find.text('Harare North'), findsOneWidget);

      // Pin the agent, then let them see everything again.
      await tester.tap(find.byKey(const ValueKey('branch-of-u-agent-null')));
      await settle(tester);
      await pickInSheet(tester, 'Harare North');
      expect(bodyOf(sent(test, 'PUT', '$org/members/u-agent/branch').single), {
        'branch_id': 'b1',
      });
      expect(
        find.text('Tatenda Dube is pinned to Harare North.'),
        findsOneWidget,
      );
      expect(find.text('1 pinned'), findsOneWidget);

      await tester.tap(find.byKey(const Key('branch-rename-b1')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('branch-name')),
        'Borrowdale',
      );
      await tester.tap(find.byKey(const Key('branch-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PATCH', '$org/branches/b1').single), {
        'name': 'Borrowdale',
      });

      await tester.tap(find.byKey(const Key('branch-archive-b1')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PATCH', '$org/branches/b1').last), {
        'active': false,
      });
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('Use again'), findsOneWidget);
    });

    testWidgets('the team menu is only for owners and managers', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        '$org/members'.get: (_) => members,
        '$org/invitations'.get: (_) => {'items': <Object>[]},
        '$org/join-requests'.get: (_) => {'items': <Object>[]},
      });
      await pumpInApp(tester, test, const TeamScreen(organisationId: 'org-1'));
      await settle(tester);
      await tester.tap(find.byKey(const Key('team-more')));
      await settle(tester);
      expect(find.text('Branches'), findsOneWidget);
      expect(find.text('Activity log'), findsOneWidget);
      await tester.tap(find.text('Join requests'));
      await settle(tester);
      expect(find.byKey(const Key('join-empty')), findsOneWidget);
    });
  });

  group('join requests', () {
    testWidgets('approve, or decline with a reason', (tester) async {
      final test = TestServices();
      serve(test, {
        '$org/join-requests'.get: (_) => {
          'items': [joinRequest()],
        },
        'POST $org/join-requests/j1/approve': (_) => {
          'join_request': joinRequest(status: 'APPROVED'),
        },
        'POST $org/join-requests/j1/decline': (_) =>
            failure(409, 'JOIN_REQUEST_STATE_CONFLICT'),
      });
      await pumpInApp(
        tester,
        test,
        const JoinRequestsScreen(organisationId: 'org-1'),
      );
      await settle(tester);
      expect(find.text('Chipo Banda'), findsOneWidget);
      // The applicant's address stays masked.
      expect(find.textContaining('c•••@example.test'), findsOneWidget);
      expect(find.textContaining('2 documents'), findsOneWidget);

      await tester.tap(find.byKey(const Key('join-decline-j1')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('join-decline-reason')),
        'no',
      );
      await tester.tap(find.byKey(const Key('join-decline-confirm')));
      await settle(tester);
      expect(
        find.text('Give a reason of at least 5 characters.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('join-decline-reason')),
        'We are not hiring now.',
      );
      await tester.tap(find.byKey(const Key('join-decline-confirm')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'POST', '$org/join-requests/j1/decline').single),
        {'reason': 'We are not hiring now.'},
      );
      expect(find.byKey(const Key('join-note')), findsOneWidget);

      await tester.tap(find.byKey(const Key('join-approve-j1')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('join-approve-confirm')));
      await settle(tester);
      expect(sent(test, 'POST', '$org/join-requests/j1/approve'), hasLength(1));
      expect(find.text('Chipo Banda is on the team.'), findsOneWidget);
    });
  });

  testWidgets('the activity log pages through the changes', (tester) async {
    final test = TestServices();
    serve(test, {
      '$org/audit'.get: (r) {
        final page = int.parse(r.url.queryParameters['page']!);
        return {
          'items': [
            {
              'id': 'e$page',
              'action': 'MEMBER_ROLE_CHANGED',
              'action_label': page == 1 ? 'Role changed' : 'Invitation sent',
              'actor': {'user_id': 'u-owner', 'name': 'Rudo Moyo'},
              'target': {
                'type': 'MEMBER',
                'id': 'u-agent',
                'label': 'Tatenda Dube',
              },
              'before': null,
              'after': null,
              'at': '2026-12-2${page}T08:00:00Z',
            },
          ],
          'page': page,
          'page_size': 20,
          'total': 2,
          'total_pages': 2,
        };
      },
    });
    await pumpInApp(
      tester,
      test,
      const TeamAuditScreen(organisationId: 'org-1'),
    );
    await settle(tester);
    expect(find.text('Role changed: Tatenda Dube'), findsOneWidget);
    expect(find.textContaining('by Rudo Moyo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('audit-more')));
    await settle(tester);
    expect(find.text('Invitation sent: Tatenda Dube'), findsOneWidget);
    expect(find.byKey(const Key('audit-more')), findsNothing);
  });

  group('contacts in and out', () {
    test('an import report says what each row does', () {
      final report = ImportReport.fromJson({
        'dry_run': true,
        'total_rows': 3,
        'summary': {'create': 1, 'duplicate': 1, 'error': 1},
        'rows': [
          {'row': 2, 'status': 'CREATE', 'name': 'Ana'},
          {
            'row': 3,
            'status': 'DUPLICATE',
            'name': 'Ben',
            'duplicate_of': ['c-1'],
          },
          {
            'row': 4,
            'status': 'ERROR',
            'name': '',
            'errors': {'name': 'is required'},
          },
        ],
      });
      expect(report.create, 1);
      expect(
        [for (final r in report.skipped) '${r.row}: ${r.problem}'],
        ['3: Already in your contacts.', '4: name: is required'],
      );
    });

    testWidgets('preview a CSV, then import the new rows', (tester) async {
      final test = TestServices();
      serve(test, {
        'POST $contacts/import': (r) =>
            r.url.queryParameters['dry_run'] == 'true'
            ? {
                'dry_run': true,
                'total_rows': 2,
                'summary': {'create': 1, 'duplicate': 1, 'error': 0},
                'rows': [
                  {'row': 2, 'status': 'CREATE', 'name': 'Ana Phiri'},
                  {
                    'row': 3,
                    'status': 'DUPLICATE',
                    'name': 'Tariro Moyo',
                    'duplicate_of': ['c-1'],
                  },
                ],
              }
            : {
                'dry_run': false,
                'total_rows': 2,
                'summary': {
                  'create': 1,
                  'duplicate': 1,
                  'error': 0,
                  'created': 1,
                },
                'rows': <Object>[],
              },
      });
      await pumpInApp(tester, test, const ContactImportScreen(book: book));
      await settle(tester);

      // Only a CSV is sent.
      test.pickedFile = (bytes: utf8.encode('x'), name: 'people.xlsx');
      await tester.tap(find.byKey(const Key('import-choose')));
      await settle(tester);
      expect(find.textContaining('Choose a CSV file'), findsOneWidget);
      expect(sent(test, 'POST', '$contacts/import'), isEmpty);

      test.pickedFile = (
        bytes: utf8.encode('name\nAna Phiri\nTariro Moyo\n'),
        name: 'people.csv',
      );
      await tester.tap(find.byKey(const Key('import-choose')));
      await settle(tester);
      final preview = sent(test, 'POST', '$contacts/import').single;
      expect(preview.url.queryParameters, {'dry_run': 'true'});
      expect(
        latin1.decode(preview.bodyBytes),
        contains('filename="people.csv"'),
      );
      expect(
        find.text('1 new contact to import · 1 duplicate left out'),
        findsOneWidget,
      );
      expect(
        find.text('Row 3 (Tariro Moyo): Already in your contacts.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('import-run')));
      await settle(tester);
      expect(
        sent(test, 'POST', '$contacts/import').last.url.queryParameters,
        isEmpty,
      );
      expect(find.text('1 contact imported from people.csv.'), findsOneWidget);
    });

    testWidgets('export saves a CSV; a refusal is said plainly', (
      tester,
    ) async {
      final test = TestServices();
      var allowed = true;
      serve(test, {
        'GET $contacts': (_) => {
          'items': [contactJson()],
          'page': 1,
          'page_size': 25,
          'total': 1,
          'total_pages': 1,
          'stage_counts': <String, int>{},
        },
        'GET $contacts/export.csv': (_) => allowed
            ? http.Response('id,name\nc-1,Tariro Moyo\n', 200)
            : failure(403, 'FORBIDDEN'),
      });
      await pumpInApp(tester, test, const ContactsScreen(books: [book]));
      await settle(tester);
      await tester.tap(find.byKey(const Key('contacts-export')));
      await settle(tester);
      expect(test.savedFiles.single.mimeType, 'text/csv');
      expect(
        test.savedFiles.single.name,
        matches(r'^contacts-\d{4}-\d{2}-\d{2}\.csv$'),
      );
      expect(
        utf8.decode(test.savedFiles.single.bytes),
        contains('Tariro Moyo'),
      );
      allowed = false;
      await tester.tap(find.byKey(const Key('contacts-export')));
      await settle(tester);
      expect(test.savedFiles, hasLength(1));
      expect(
        find.textContaining('Only the owner and managers'),
        findsOneWidget,
      );
    });

    testWidgets('merge a duplicate into a contact after a warning', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET $contacts/c-1': (_) => body(),
        'GET $contacts/c-1/timeline': (_) => timeline,
        'GET $contacts': (_) => {
          'items': [contactJson(), contactJson(id: 'c-2', name: 'T. Moyo')],
          'page': 1,
          'page_size': 25,
          'total': 2,
          'total_pages': 1,
          'stage_counts': <String, int>{},
        },
        'POST $contacts/merge': (_) => body(),
      });
      await pumpInApp(
        tester,
        test,
        const ContactScreen(book: book, id: 'c-1'),
        size: const Size(390, 4000),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('contact-merge')));
      await settle(tester);
      // The contact itself is not offered.
      expect(find.byKey(const Key('merge-c-1')), findsNothing);
      await tester.tap(find.byKey(const Key('merge-c-2')));
      await settle(tester);
      expect(find.textContaining('This cannot be undone.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('merge-confirm')));
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '$contacts/merge').single), {
        'keep_id': 'c-1',
        'merge_ids': ['c-2'],
      });
      expect(find.text('Merged.'), findsOneWidget);
    });

    testWidgets('someone who only reads the book is offered none of it', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET $contacts': (_) => {
          'items': [contactJson()],
          'page': 1,
          'page_size': 25,
          'total': 1,
          'total_pages': 1,
          'stage_counts': <String, int>{},
        },
      });
      await pumpInApp(
        tester,
        test,
        const ContactsScreen(
          books: [ContactBook(id: 'org-1', name: 'S', canWrite: false)],
        ),
      );
      await settle(tester);
      expect(find.byKey(const Key('contacts-import')), findsNothing);
      expect(find.byKey(const Key('contacts-export')), findsNothing);
    });
  });
}

extension on String {
  String get get => 'GET $this';
}
