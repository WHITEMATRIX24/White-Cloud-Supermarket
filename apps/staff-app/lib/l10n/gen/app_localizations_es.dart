// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Plantilla Flutter';

  @override
  String get homeTitle => 'Inicio';

  @override
  String get homeWelcome => 'Bienvenido a tu Plantilla Flutter';

  @override
  String get homeSubtitle => 'Un punto de partida listo para producciÃ³n.';

  @override
  String get homeCounterSubtitle => 'Un ejemplo simple de estado sÃ­ncrono.';

  @override
  String get homeComponentsSubtitle => 'Explora el kit de componentes.';

  @override
  String get counterTitle => 'Contador';

  @override
  String counterValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count veces',
      one: 'una vez',
      zero: 'ninguna vez',
    );
    return 'Has presionado el botÃ³n $_temp0';
  }

  @override
  String get postsTitle => 'Publicaciones';

  @override
  String get postDetailTitle => 'Detalle de la publicaciÃ³n';

  @override
  String postAuthor(int userId) {
    return 'Autor #$userId';
  }

  @override
  String get retry => 'Reintentar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get comingSoon => 'PrÃ³ximamente.';

  @override
  String get emptyPosts => 'AÃºn no hay publicaciones para mostrar.';

  @override
  String routeNotFound(String location) {
    return 'PÃ¡gina no encontrada: $location';
  }

  @override
  String get tabHome => 'Inicio';

  @override
  String get tabPosts => 'Publicaciones';

  @override
  String get tabProfile => 'Perfil';

  @override
  String get loginTitle => 'Bienvenido de nuevo';

  @override
  String get loginSubtitle => 'Inicia sesiÃ³n para continuar.';

  @override
  String get emailLabel => 'Correo';

  @override
  String get emailInvalid => 'Ingresa un correo vÃ¡lido.';

  @override
  String get passwordLabel => 'ContraseÃ±a';

  @override
  String get passwordTooShort => 'La contraseÃ±a es demasiado corta.';

  @override
  String get loginButton => 'Iniciar sesiÃ³n';

  @override
  String get logout => 'Cerrar sesiÃ³n';

  @override
  String get logoutConfirmTitle => 'Â¿Cerrar sesiÃ³n?';

  @override
  String get logoutConfirmMessage => 'TendrÃ¡s que iniciar sesiÃ³n de nuevo.';

  @override
  String get guestName => 'Usuario Demo';

  @override
  String get guestEmail => 'demo@example.com';

  @override
  String get profileAccountSection => 'Cuenta';

  @override
  String get profileNotifications => 'Notificaciones';

  @override
  String get profileAbout => 'Acerca de';

  @override
  String get componentsTitle => 'Componentes';

  @override
  String get componentsButtons => 'Botones';

  @override
  String get componentsInputs => 'Entradas';

  @override
  String get componentsFeedback => 'RetroalimentaciÃ³n';

  @override
  String get componentsData => 'VisualizaciÃ³n de datos';

  @override
  String get componentsCardExample =>
      'Las tarjetas agrupan contenido relacionado.';

  @override
  String get errorNetwork => 'Sin conexiÃ³n a internet. IntÃ©ntalo de nuevo.';

  @override
  String get errorServer =>
      'Algo saliÃ³ mal de nuestro lado. IntÃ©ntalo mÃ¡s tarde.';

  @override
  String get errorData => 'Recibimos datos inesperados. IntÃ©ntalo de nuevo.';

  @override
  String get errorCache => 'No se pudieron leer los datos locales.';

  @override
  String get errorUnknown => 'OcurriÃ³ un error inesperado.';
}
