import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/fy/fy.dart';

void main() {
  testWidgets('入场播完后父级重建，包着的带状态子组件不被重建', (tester) async {
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListView(
              children: [
                FyIn(
                  child: _Probe(
                    onBuild: () => builds++,
                    onRebuildParent: () => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // 入场（160ms）播完
    await tester.pumpAndSettle();
    final builtBefore = builds;
    expect(builtBefore, greaterThan(0));

    await tester.tap(find.text('rebuild parent'));
    await tester.pump();

    // 父级重建只走子组件的 didUpdateWidget，不新建 State
    expect(builds, builtBefore);
  });

  testWidgets('系统要求减少动效时直接显示终态', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(home: Scaffold(body: FyIn(child: Text('内容')))),
      ),
    );
    expect(find.text('内容'), findsOneWidget);
  });
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onBuild, required this.onRebuildParent});

  final VoidCallback onBuild;
  final VoidCallback onRebuildParent;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onBuild();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: widget.onRebuildParent,
    child: const Text('rebuild parent'),
  );
}
