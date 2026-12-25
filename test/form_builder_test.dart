import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/applications/form_builder.dart';
import 'package:rightproperty365/features/applications/form_builder_screens.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';

import 'support.dart';
import 'tradesmen_test.dart' show pickInSheet, sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

const _base = '/v1/agent/organisations/org-1/forms';

Map<String, Object?> dashboard(String role) => {
  'organisations': [
    {
      'id': 'org-1',
      'name': 'Sample Estates',
      'kind': 'AGENCY',
      'market_code': 'ZW',
      'role': role,
      'role_label': role,
      'can_manage_listings': true,
    },
  ],
  'direct_owner': false,
  'capabilities': <String, Object>{},
  'counters': <Object>[],
};

Map<String, Object?> form({
  String id = 'f1',
  int version = 1,
  String status = 'DRAFT',
  bool canEdit = true,
  List<Object?>? sections,
}) => {
  'id': id,
  'family_id': 'fam-1',
  'version': version,
  'status': status,
  'organisation_id': 'org-1',
  'name': 'Rental application',
  'market_code': 'ZW',
  'purpose': 'To choose a tenant.',
  'privacy_notice': 'We keep your answers private.',
  'retention_days': 365,
  'expires_at': null,
  'sections':
      sections ??
      [
        {
          'key': 'about',
          'title': 'About you',
          'description': null,
          'fields': [
            {
              'key': 'employed',
              'type': 'single_choice',
              'label': 'Are you employed?',
              'required': true,
              'options': [
                {'value': 'yes', 'label': 'Yes'},
                {'value': 'no', 'label': 'No'},
              ],
            },
            {
              'key': 'employer',
              'type': 'short_text',
              'label': 'Employer',
              'required': false,
              'visible_if': {'field': 'employed', 'equals': 'yes'},
            },
          ],
        },
      ],
  'warnings': status == 'DRAFT'
      ? [
          {
            'code': 'SENSITIVE',
            'section': 'about',
            'field': 'employer',
            'match': 'id',
            'message': 'Collect government IDs only when necessary.',
          },
        ]
      : <Object>[],
  'submission_count': 0,
  'locked': false,
  'can_edit': canEdit,
  'updated_at': '2026-12-25T08:00:00Z',
};

void main() {
  setUp(forgetAdminCountries);

  group('form rules', () {
    test('keys come from labels and never collide', () {
      expect(keyFromLabel('Monthly income (USD)?'), 'monthly_income_usd');
      expect(keyFromLabel('2 referees'), 'q_2_referees');
      expect(keyFromLabel('???'), 'question');
      expect(uniqueKey('income', ['income', 'income_2']), 'income_3');
    });

    test('says what stops a form from being saved', () {
      final f = BuilderForm(
        marketCode: 'ZW',
        retentionDays: 10,
        sections: [
          BuilderSection(
            key: 's',
            fields: [
              BuilderField(
                key: 'pets',
                type: 'multiple_choice',
                label: 'Pets',
                options: [BuilderOption('dog', 'Dog')],
                max: 3,
              ),
              BuilderField(
                key: 'which',
                type: 'short_text',
                label: 'Which',
                showIfField: 'later',
                showIfValues: ['x'],
              ),
            ],
          ),
        ],
      );
      expect(f.problems(), [
        'Give the form a name.',
        'Say what the answers are used for.',
        'Write the privacy notice applicants read first.',
        'Keep answers for 30 to 3650 days.',
        'Give section 1 a title.',
        '“Pets” needs at least 2 choices.',
        '“Pets”: it cannot ask for more choices than it offers.',
        '“Which” is shown depending on a question that does not come before '
            'it.',
      ]);
    });

    test('reads and writes a definition without losing its rule', () {
      final f = BuilderForm.fromJson(form());
      expect(f.problems(), isEmpty);
      expect(f.warnings, ['Collect government IDs only when necessary.']);
      final employer = f.sections.single.fields.last;
      expect(employer.showIfValues, ['yes']);
      expect(employer.toJson()['visible_if'], {
        'field': 'employed',
        'equals': 'yes',
      });
      expect(f.choicesBefore(employer).single.key, 'employed');
      // A text question sends no options.
      expect(employer.toJson().containsKey('options'), isFalse);
    });
  });

  testWidgets('a manager writes a form and publishes it', (tester) async {
    final test = TestServices();
    var status = 'DRAFT';
    Map<String, dynamic>? saved;
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard('MANAGER'),
      'GET $_base': (_) => {'items': <Object>[]},
      'POST $_base': (r) {
        saved = bodyOf(r);
        return jsonResponse(201, {
          'form': form(sections: saved!['sections'] as List),
        });
      },
      'PATCH $_base/f1': (r) => {
        'form': form(sections: bodyOf(r)['sections'] as List),
        'new_version': false,
      },
      'POST $_base/f1/publish': (_) {
        status = 'PUBLISHED';
        return {'form': form(status: status)};
      },
    });
    await pumpInApp(
      tester,
      test,
      const FormsScreen(),
      size: const Size(390, 4200),
    );
    await settle(tester);
    expect(find.byKey(const Key('forms-empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-new')));
    await settle(tester);

    // Nothing is sent until the form is complete.
    await tester.tap(find.byKey(const Key('form-save')));
    await settle(tester);
    expect(find.text('• Give the form a name.'), findsOneWidget);
    expect(find.text('• Add at least one question.'), findsOneWidget);
    expect(sent(test, 'POST', _base), isEmpty);

    await tester.enterText(
      find.byKey(const Key('form-name')),
      'Rental application',
    );
    await tester.enterText(
      find.byKey(const Key('form-purpose')),
      'To choose a tenant.',
    );
    await tester.enterText(
      find.byKey(const Key('form-privacy')),
      'We keep your answers private.',
    );

    // A choice question.
    await tester.tap(find.byKey(const Key('question-add-0')));
    await settle(tester);
    await pickInSheet(tester, 'One choice');
    await tester.tap(find.byKey(const Key('question-done')));
    await settle(tester);
    expect(find.text('Write the question.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('question-label')),
      'Are you employed?',
    );
    await tester.tap(find.byKey(const Key('question-required')));
    await tester.tap(find.byKey(const Key('question-done')));
    await settle(tester);
    expect(find.text('Are you employed?'), findsOneWidget);
    expect(find.text('One choice · required'), findsOneWidget);

    // A follow-up shown only for one answer.
    await tester.tap(find.byKey(const Key('question-add-0')));
    await settle(tester);
    await pickInSheet(tester, 'Short answer');
    await tester.enterText(find.byKey(const Key('question-label')), 'Employer');
    await tester.tap(find.byKey(const ValueKey('question-show-if-null')));
    await settle(tester);
    await pickInSheet(tester, 'When “Are you employed?” is…');
    await tester.tap(find.byKey(const Key('show-if-option_1')));
    await tester.tap(find.byKey(const Key('question-done')));
    await settle(tester);
    expect(
      find.text('Short answer · optional · shown sometimes'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('form-save')));
    await settle(tester);
    expect(saved!['name'], 'Rental application');
    expect(saved!['market_code'], 'ZW');
    expect(saved!['retention_days'], 365);
    final fields =
        ((saved!['sections'] as List).single as Map)['fields'] as List;
    expect(fields.first, {
      'key': 'are_you_employed',
      'type': 'single_choice',
      'label': 'Are you employed?',
      'help': null,
      'required': true,
      'options': [
        {'value': 'option_1', 'label': 'Option 1'},
        {'value': 'option_2', 'label': 'Option 2'},
      ],
      'visible_if': null,
    });
    expect((fields.last as Map)['key'], 'employer');
    expect((fields.last as Map)['visible_if'], {
      'field': 'are_you_employed',
      'equals': 'option_1',
    });
    expect(find.text('The draft is saved.'), findsOneWidget);
    // The API's warning about sensitive questions is shown.
    expect(
      find.text('Collect government IDs only when necessary.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('form-publish')));
    await settle(tester);
    expect(sent(test, 'PATCH', '$_base/f1'), hasLength(1));
    await tester.tap(find.byKey(const Key('form-confirm')));
    await settle(tester);
    expect(sent(test, 'POST', '$_base/f1/publish'), hasLength(1));
    expect(find.text('Published.'), findsOneWidget);
    expect(find.byKey(const Key('form-retire')), findsOneWidget);
  });

  testWidgets('editing a published form starts its next version', (
    tester,
  ) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard('OWNER'),
      'GET $_base': (_) => {
        'items': [form(status: 'PUBLISHED')],
      },
      'GET $_base/f1': (_) => {
        'form': form(status: 'PUBLISHED'),
        'versions': <Object>[],
      },
      'PATCH $_base/f1': (_) => jsonResponse(201, {
        'form': form(id: 'f2', version: 2),
        'new_version': true,
      }),
      'POST $_base/f2/retire': (_) => failure(409, 'FORM_STATE_CONFLICT'),
    });
    await pumpInApp(
      tester,
      test,
      const FormsScreen(),
      size: const Size(390, 4200),
    );
    await settle(tester);
    expect(find.text('Version 1 · ZW · 2 questions'), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-f1')));
    await settle(tester);
    expect(find.text('Save as version 2'), findsOneWidget);
    // Reorder: the follow-up cannot come before the question it depends on.
    await tester.tap(find.byKey(const Key('question-up-employer')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('form-save')));
    await settle(tester);
    expect(find.textContaining('does not come before it'), findsOneWidget);
    expect(sent(test, 'PATCH', '$_base/f1'), isEmpty);
    await tester.tap(find.byKey(const Key('question-down-employer')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('form-save')));
    await settle(tester);
    expect(find.textContaining('saved as version 2, a draft'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(find.text('Version 2'), findsOneWidget);
  });

  testWidgets('an agent reads a form but changes nothing', (tester) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard('AGENT'),
      'GET $_base': (_) => {
        'items': [form(status: 'PUBLISHED', canEdit: false)],
      },
      'GET $_base/f1': (_) => {
        'form': form(status: 'PUBLISHED', canEdit: false),
      },
    });
    await pumpInApp(
      tester,
      test,
      const FormsScreen(),
      size: const Size(390, 4200),
    );
    await settle(tester);
    expect(find.byKey(const Key('form-new')), findsNothing);
    await tester.tap(find.byKey(const Key('form-f1')));
    await settle(tester);
    expect(find.byKey(const Key('form-read-only')), findsOneWidget);
    expect(find.byKey(const Key('form-save')), findsNothing);
    expect(find.byKey(const Key('question-add-0')), findsNothing);
  });

  testWidgets('the editor fits at 200% text', (tester) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard('OWNER'),
      'GET $_base': (_) => {
        'items': [form()],
      },
      'GET $_base/f1': (_) => {'form': form()},
    });
    await pumpInApp(
      tester,
      test,
      const FormsScreen(),
      textScale: 2,
      size: const Size(360, 7000),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('form-f1')));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  test("the website's form links open the app's page", () async {
    final test = TestServices();
    for (final link in [
      '/agent/forms',
      '/agent/forms/new',
      '/agent/forms/f1',
    ]) {
      final to = await resolveNotificationLink(link, test.services);
      expect((to as InApp).location, Routes.forms);
    }
  });
}
