import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/settings/key_value_settings.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/l10n/term_overrides.dart';

void main() {
  tearDown(() => AppText.setOverrides(const {}));

  test('each language accepts only its own letters', () {
    expect(TermOverrides.purityProblem(AppLocale.bangla, 'ছাত্র-ছাত্রী'), isNull);
    expect(TermOverrides.purityProblem(AppLocale.bangla, 'Students'), 'rename_bangla_only');
    expect(TermOverrides.purityProblem(AppLocale.english, 'Pupils'), isNull);
    expect(TermOverrides.purityProblem(AppLocale.english, 'ছাত্র'), 'rename_english_only');
    expect(TermOverrides.purityProblem(AppLocale.bangla, '  '), 'rename_empty');
    expect(TermOverrides.purityProblem(AppLocale.english, 'a {count}'), 'rename_braces');
  });

  test('saved names replace labels in that language only, and bad entries are ignored', () async {
    final settings = InMemoryKeyValueSettings();
    await TermOverrides.save(settings, {
      AppLocale.bangla: {'people_student': 'ছাত্র-ছাত্রী'},
      AppLocale.english: {},
    });
    expect(AppText.get(AppLocale.bangla, 'people_student'), 'ছাত্র-ছাত্রী');
    expect(AppText.get(AppLocale.english, 'people_student'), AppText.original(AppLocale.english, 'people_student'));

    await settings.write(
      TermOverrides.storageKey,
      '{"bangla":{"people_student":"Students","no_such_key":"নাম","group_student":"শ্রেণি"}}',
    );
    await TermOverrides.apply(settings);
    expect(AppText.get(AppLocale.bangla, 'people_student'), AppText.original(AppLocale.bangla, 'people_student'));
    expect(AppText.get(AppLocale.bangla, 'group_student'), 'শ্রেণি');
  });

  test('a school can rename its people, classes and modules', () {
    const school = BusinessProfile(
      id: 's',
      name: 'স',
      workspaceKind: WorkspaceKind.institution,
      businessType: BusinessType.school,
    );
    final keys = TermOverrides.renamableKeys(WorkspaceProfileRegistry.forProfile(school));
    expect(keys, containsAll(['people_student', 'group_student', 'collect_student']));
    expect(keys.where((k) => k.startsWith('module_')), isNotEmpty);
    expect(keys.every((k) => !AppText.original(AppLocale.bangla, k).contains('{')), isTrue);
  });
}
