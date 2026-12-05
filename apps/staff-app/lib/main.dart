import 'package:white_cloud_staff/app/app.dart';
import 'package:white_cloud_staff/bootstrap.dart';

/// Default entry point.
///
/// Flavor-specific entry points (e.g. `main_dev.dart`, `main_prod.dart`) can
/// call [bootstrap] with different configuration while reusing [App].
void main() => bootstrap(App.new);
