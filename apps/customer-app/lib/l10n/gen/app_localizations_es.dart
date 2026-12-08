// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'White Cloud Supermarket';

  @override
  String get retry => 'Reintentar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get tabHome => 'Inicio';

  @override
  String get errorNetwork => 'Sin conexión a internet. Inténtalo de nuevo.';

  @override
  String get errorServer =>
      'Algo salió mal de nuestro lado. Inténtalo más tarde.';

  @override
  String get errorData => 'Recibimos datos inesperados. Inténtalo de nuevo.';

  @override
  String get errorCache => 'No se pudieron leer los datos locales.';

  @override
  String get errorUnknown => 'Ocurrió un error inesperado.';

  @override
  String get shopRetry => 'Intentar de nuevo';

  @override
  String get shopContinue => 'Continuar';

  @override
  String get shopWorking => 'Espera un momento…';

  @override
  String get shopOffline =>
      'Sin conexión. Comprueba tu red e inténtalo de nuevo.';

  @override
  String get shopUnavailable =>
      'No se pudo completar la solicitud. Inténtalo de nuevo.';

  @override
  String get restoreUnavailable =>
      'No se pudo restaurar tu sesión. Comprueba tu conexión e inténtalo de nuevo.';

  @override
  String get restoringSession => 'Restaurando tu sesión';

  @override
  String get onboardHeading => 'Tus compras a domicilio';

  @override
  String get onboardBody =>
      'Consulta tu zona de entrega, explora los productos disponibles y sigue tus pedidos.';

  @override
  String get loginHeading => 'Inicia sesión con tu móvil';

  @override
  String get welcomeTitle => 'Bienvenido a';

  @override
  String get newToWhiteCloud => '¿Eres nuevo en White Cloud?';

  @override
  String get createCustomerAccount => 'Crear una cuenta';

  @override
  String get continueAsGuest => 'Continuar como invitado';

  @override
  String get welcomeTagline => 'Tu supermercado de todos los días en la nube.';

  @override
  String get homeHeroTitle => 'Productos frescos';

  @override
  String get homeHeroLine => 'para todos los días';

  @override
  String get homeHeroBody => 'Productos de diario, frutas frescas y más.';

  @override
  String get homeShopNow => 'Comprar ahora';

  @override
  String get homeBestOffers => 'Las mejores ofertas de hoy';

  @override
  String get homeDeals => 'Grandes ofertas';

  @override
  String get homeSelection => 'Amplia variedad';

  @override
  String get homeCategories => 'Compra por categoría';

  @override
  String get homeViewAll => 'Ver todo';

  @override
  String get homeAdd => 'Añadir';

  @override
  String get homeViewCart => 'Ver carrito';

  @override
  String homeDiscount(int percent) {
    return '$percent% DTO.';
  }

  @override
  String get loginBody =>
      'Enviaremos un código de un solo uso para verificar tu número.';

  @override
  String get verifyHeading => 'Verifica tu número de móvil';

  @override
  String verifyBody(String digits) {
    return 'Introduce el código de seis dígitos enviado al número que termina en $digits.';
  }

  @override
  String get otpField => 'Código de verificación';

  @override
  String get otpValidation => 'Introduce los seis dígitos.';

  @override
  String get mobileField => 'Número de móvil';

  @override
  String get mobileValidation =>
      'Introduce un número de móvil indio válido de 10 dígitos.';

  @override
  String get otpExpired => 'El código ha caducado. Solicita uno nuevo.';

  @override
  String get authThrottled =>
      'Demasiados intentos. Espera antes de volver a intentarlo.';

  @override
  String get otpRejected => 'Comprueba el código o solicita uno nuevo.';

  @override
  String get verifyAction => 'Verificar e iniciar sesión';

  @override
  String get sendCode => 'Enviar código';

  @override
  String get resendCode => 'Reenviar código';

  @override
  String resendTimer(int seconds) {
    return 'Reenviar en $seconds s';
  }

  @override
  String get editMobile => 'Cambiar número';

  @override
  String get tabCategories => 'Categorías';

  @override
  String get tabCart => 'Carrito';

  @override
  String get tabOrders => 'Pedidos';

  @override
  String get tabAccount => 'Cuenta';

  @override
  String get shopChanged =>
      'Los datos cambiaron. Actualiza y confirma la información.';

  @override
  String get priceChanged =>
      'El precio cambió. Revisa el nuevo total antes de continuar.';

  @override
  String get productsUnavailable =>
      'Algunos productos no están disponibles. Revisa tu carrito.';

  @override
  String get capacityUnavailable =>
      'No hay capacidad de entrega para esta solicitud.';

  @override
  String get storeClosed => 'La tienda asignada está cerrada.';

  @override
  String get quoteExpired => 'El presupuesto caducó. Solicita un nuevo total.';

  @override
  String get chooseCartAddress =>
      'Selecciona una dirección de entrega para este carrito.';

  @override
  String get sessionExpired => 'Tu sesión caducó. Inicia sesión de nuevo.';

  @override
  String get shopDenied => 'Este elemento no está disponible para tu cuenta.';

  @override
  String get shopInvalid => 'Comprueba los datos e inténtalo de nuevo.';

  @override
  String get shopDeliverTo => 'Entregar en';

  @override
  String get shopAddress => 'Dirección de entrega';

  @override
  String get chooseAddress => 'Elegir dirección de entrega';

  @override
  String get savedAddresses => 'Direcciones guardadas';

  @override
  String get addAddress => 'Añadir dirección';

  @override
  String get editAddress => 'Editar dirección';

  @override
  String get archiveAddress => 'Archivar dirección';

  @override
  String get archivePrompt => '¿Quitar esta dirección de tu lista?';

  @override
  String get setDefault => 'Establecer como predeterminada';

  @override
  String get defaultAddress => 'Dirección predeterminada';

  @override
  String get selectAddress => 'Entregar aquí';

  @override
  String get addressEmpty => 'No tienes direcciones guardadas.';

  @override
  String get postalCode => 'Código postal';

  @override
  String get postalInvalid =>
      'Introduce un código postal válido de seis dígitos.';

  @override
  String get checkArea => 'Consultar zona de entrega';

  @override
  String get areaUnsupported => 'No hay entregas en esta zona.';

  @override
  String get areaSupported => 'Hay entregas en esta zona.';

  @override
  String get feeEstimate => 'Tarifa estimada de entrega';

  @override
  String get deliveryWindow => 'Franja de entrega';

  @override
  String get chooseDelivery =>
      'Elige una zona de entrega para ver los productos.';

  @override
  String get addressLabel => 'Etiqueta de la dirección';

  @override
  String get addressRecipient => 'Nombre de la persona destinataria';

  @override
  String get addressBuilding => 'Edificio y número';

  @override
  String get addressStreet => 'Calle';

  @override
  String get addressLocality => 'Barrio';

  @override
  String get addressCity => 'Ciudad';

  @override
  String get addressState => 'Estado';

  @override
  String get addressLandmark => 'Punto de referencia (opcional)';

  @override
  String get addressInstructions => 'Indicaciones de entrega (opcional)';

  @override
  String get requiredField => 'Introduce un valor.';

  @override
  String get shopSave => 'Guardar';

  @override
  String get shopCancel => 'Cancelar';

  @override
  String get shopArchive => 'Archivar';

  @override
  String get shopSignIn => 'Iniciar sesión';

  @override
  String get shopBrowse => 'Explorar productos';

  @override
  String get catalogueHeading => 'Comprar';

  @override
  String get catalogueSearch => 'Buscar productos';

  @override
  String get catalogueEmpty => 'No se encontraron productos.';

  @override
  String get catalogueMore => 'Cargar más';

  @override
  String catalogueCached(String checkedAt) {
    return 'Sin conexión. Productos consultados por última vez el $checkedAt. El precio y la disponibilidad pueden haber cambiado.';
  }

  @override
  String get catalogueBrands => 'Explorar categorías';

  @override
  String get catalogueAll => 'Todos los productos';

  @override
  String get productAvailability => 'Disponible';

  @override
  String get productUnavailable => 'No disponible';

  @override
  String get productAdd => 'Añadir al carrito';

  @override
  String get productAdded => 'Carrito actualizado';

  @override
  String get productQuantity => 'Cantidad';

  @override
  String get productIncrease => 'Aumentar cantidad';

  @override
  String get productDecrease => 'Reducir cantidad';

  @override
  String get productDeclarations => 'Información del producto';

  @override
  String get productUnknownAllergens =>
      'Información de alérgenos no disponible.';

  @override
  String get productMrp => 'Precio máximo';

  @override
  String get productIngredients => 'Ingredientes';

  @override
  String get productNutrition => 'Nutrición';

  @override
  String get productAllergens => 'Alérgenos';

  @override
  String get productMayContain => 'Puede contener';

  @override
  String get productStorage => 'Conservación';

  @override
  String get productMaker => 'Fabricante';

  @override
  String get productOrigin => 'País de origen';

  @override
  String get productNutritionBasis => 'Base nutricional';

  @override
  String get productServing => 'Tamaño de porción';

  @override
  String get productImporter => 'Importador';

  @override
  String get productCare => 'Atención al consumidor';

  @override
  String get productClassification => 'Clasificación de alimentos';

  @override
  String get productFssai => 'FSSAI';

  @override
  String get productNotDeclared => 'No consta en la etiqueta aprobada';

  @override
  String get productNetQuantity => 'Cantidad neta';

  @override
  String get shopRemove => 'Quitar';

  @override
  String get cartEmpty => 'Tu carrito está vacío.';

  @override
  String get cartEstSubtotal => 'Subtotal estimado de productos';

  @override
  String get cartAvailability =>
      'Los precios y la disponibilidad se comprueban al finalizar.';

  @override
  String get cartUnknownProduct => 'Producto';

  @override
  String get checkoutTitle => 'Finalizar compra';

  @override
  String get checkoutReview => 'Obtener presupuesto actual';

  @override
  String get checkoutPlace => 'Confirmar y hacer pedido';

  @override
  String get checkoutSubtotal => 'Subtotal de productos';

  @override
  String get checkoutDelivery => 'Tarifa de entrega';

  @override
  String get checkoutTax => 'Impuestos totales';

  @override
  String get checkoutTaxAdded => 'Impuestos añadidos';

  @override
  String get checkoutPayable => 'Total a pagar';

  @override
  String get checkoutExpires => 'Presupuesto válido hasta';

  @override
  String get checkoutRetryOrder => 'Comprobar envío del pedido';

  @override
  String get checkoutUnknown =>
      'No se sabe si se envió el pedido. Reintenta esta solicitud o revisa tus pedidos.';

  @override
  String get orderHistoryEmpty => 'Tus pedidos aparecerán aquí.';

  @override
  String get orderTitle => 'Detalles del pedido';

  @override
  String get orderTimeline => 'Seguimiento';

  @override
  String get orderConfirmed => 'Pedido confirmado';

  @override
  String get trackingAwaitingPayment => 'En espera del pago';

  @override
  String get trackingPaymentExpired => 'Plazo de pago vencido';

  @override
  String get trackingCancelled => 'Pedido cancelado';

  @override
  String get trackingPicking => 'Preparando tus productos';

  @override
  String get trackingPacked => 'Empaquetado para la entrega';

  @override
  String get trackingCancelRequested => 'Cancelación solicitada';

  @override
  String get trackingOutForDelivery => 'En reparto';

  @override
  String get trackingDelivered => 'Entregado';

  @override
  String get trackingDeliveryFailed => 'Intento de entrega fallido';

  @override
  String get trackingReturnReceived => 'Devolución recibida';

  @override
  String get trackingClosedFailed =>
      'Pedido cerrado tras un intento de entrega fallido';

  @override
  String get orderRefresh => 'Actualizar estado';

  @override
  String get orderCancel => 'Cancelar pedido';

  @override
  String get orderCancelPrompt =>
      '¿Quieres solicitar la cancelación de este pedido?';

  @override
  String get orderInvoice => 'Factura y notas de crédito';

  @override
  String get orderInvoicePending => 'La factura aún no está disponible.';

  @override
  String get orderCredits => 'Notas de crédito';

  @override
  String get creditOriginalInvoice => 'Factura original';

  @override
  String get creditTotal => 'Total del abono';

  @override
  String get orderCreditsEmpty => 'No se han emitido notas de crédito.';

  @override
  String get paymentTitle => 'Pago';

  @override
  String get paymentOpen => 'Abrir pago seguro';

  @override
  String get paymentRetry => 'Iniciar un nuevo intento de pago';

  @override
  String get paymentPending => 'Esperando confirmación del pago';

  @override
  String get paymentFailed =>
      'El intento de pago falló. Puedes reintentar mientras la reserva esté activa.';

  @override
  String get paymentExpired =>
      'La reserva caducó. Actualiza para ver si hay novedades sobre un pago tardío.';

  @override
  String get paymentLaunchFailed => 'No se pudo abrir el pago externo.';

  @override
  String get paymentHold => 'Reserva válida hasta';

  @override
  String get paymentRefunds => 'Reembolsos';

  @override
  String get paymentTest =>
      'El adaptador local usa un enlace simulado. Utiliza el flujo de prueba y actualiza el estado.';

  @override
  String get accountTitle => 'Tu cuenta';

  @override
  String get accountAbout => 'Sobre White Cloud';

  @override
  String get accountSignOut => 'Cerrar sesión';

  @override
  String get accountNotifications => 'Preferencias de notificaciones';

  @override
  String get notificationInfo =>
      'Elige mensajes opcionales. Los avisos esenciales del pedido pueden seguir enviándose.';

  @override
  String get notificationEnable => 'Activar mensajes opcionales';

  @override
  String get notificationDisable => 'Desactivar mensajes opcionales';

  @override
  String get notificationSaved => 'Preferencia guardada';

  @override
  String get supportTitle => 'Casos de soporte';

  @override
  String get supportCreate => 'Contactar con soporte';

  @override
  String get supportEmpty => 'No tienes casos de soporte.';

  @override
  String get supportCategory => 'Motivo';

  @override
  String get supportMessage => 'Mensaje';

  @override
  String get supportInvalid => 'Escribe al menos tres caracteres.';

  @override
  String get supportSend => 'Enviar mensaje';

  @override
  String get supportOpen => 'Abrir caso';

  @override
  String get supportConversation => 'Conversación';

  @override
  String get supportNoMessages => 'Todavía no hay mensajes.';

  @override
  String get invoiceSeller => 'Vendedor';

  @override
  String get invoiceDelivery => 'Dirección de entrega';

  @override
  String get invoiceSupply => 'Lugar de suministro';

  @override
  String get invoiceIssued => 'Emitida';

  @override
  String get accountName => 'Nombre visible';

  @override
  String get accountPhoneVerified => 'Teléfono verificado';

  @override
  String get profileChanged =>
      'Tu perfil cambió. Cierra este formulario y vuelve a abrirlo para revisar el perfil.';

  @override
  String get notificationInbox => 'Bandeja de entrada';

  @override
  String get notificationEmpty => 'Aún no hay novedades de pedidos.';

  @override
  String get preferenceEnabled => 'Mensajes opcionales activados';

  @override
  String get preferenceDisabled => 'Mensajes opcionales desactivados';

  @override
  String get noticeOrderConfirmed => 'Pedido confirmado';

  @override
  String get noticeDispatched => 'Pedido enviado';

  @override
  String get noticeDeliveryFailed => 'No se pudo entregar';

  @override
  String get noticeCancelled => 'Pedido cancelado';

  @override
  String get noticePaid => 'Pago confirmado';

  @override
  String get noticeRefundStarted => 'Reembolso solicitado';

  @override
  String get noticeRefundSettled => 'Reembolso completado';

  @override
  String get documentPrint => 'Imprimir';

  @override
  String get documentSaveShare => 'Guardar o compartir PDF';

  @override
  String get documentUnavailable => 'No se pudo abrir la acción del documento.';
}
