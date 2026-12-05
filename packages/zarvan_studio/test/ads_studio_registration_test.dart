import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/studio_extensions.dart';
import 'package:zarvan_studio/zarvan_studio.dart' show registerZarvanAdsStudio;

void main() {
  setUp(StudioPlugins.clear);

  test('registers the Ads project page under the ads package', () {
    registerZarvanAdsStudio();

    expect(StudioPlugins.all, hasLength(1));
    final plugin = StudioPlugins.all.single;
    expect(plugin.name, 'zarvan_ads');
    expect(plugin.projectPages, hasLength(1));
    expect(plugin.projectPages.single.id, 'ads');
    expect(plugin.projectPages.single.ownerPackage, 'zarvan_ads');
  });
}
