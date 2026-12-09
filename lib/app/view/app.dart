import 'package:kage_no_machi/l10n/l10n.dart';
import 'package:kage_no_machi/shukuba/view/shukuba_page.dart';
import 'package:kage_no_machi/tsuma_2d/view/tsuma_2d_page.dart';
import 'package:material_ui/material_ui.dart';

const bool kTsuma2dMode = bool.fromEnvironment('TSUMA_2D', defaultValue: true);

class App extends StatelessWidget {
  const new({this.useTsuma2d = kTsuma2dMode, super.key});

  final bool useTsuma2d;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kage no Machi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: useTsuma2d ? const Tsuma2dPage() : const ShukubaPage(),
    );
  }
}
