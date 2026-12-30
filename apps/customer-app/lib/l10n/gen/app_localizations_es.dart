// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get productSwipeUp => 'Desliza hacia arriba para ver detalles';

  @override
  String get productHighlights => 'Destacados';

  @override
  String get productViewDetails => 'Ver detalles';

  @override
  String get productKeyInfo => 'Información clave';

  @override
  String get productBrand => 'Marca';

  @override
  String get productMoreFrom => 'Más de';

  @override
  String get language => 'Idioma';

  @override
  String get chooseLanguage => 'Elige tu idioma';

  @override
  String get languageSaveFailed =>
      'No se pudo guardar el idioma. Inténtalo de nuevo.';

  @override
  String get newCloudUpdate => 'Tienes una novedad de White Cloud.';

  @override
  String get viewUpdate => 'Ver';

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
  String get createCustomerAccount => 'Crear cuenta';

  @override
  String get continueAsGuest => 'Continuar como invitado';

  @override
  String get authOr => 'o';

  @override
  String get signInAction => 'Iniciar sesión';

  @override
  String get featureFastDelivery => 'Entrega rápida';

  @override
  String get featureBestPrices => 'Mejores precios';

  @override
  String get featureWideSelection => 'Amplia selección';

  @override
  String get brandFooterTagline =>
      'Compras simples, en cualquier momento y lugar.';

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
  String get otpField => 'OTP / Contraseña';

  @override
  String get otpHint => 'Ingresa OTP o contraseña';

  @override
  String get otpValidation => 'Introduce los seis dígitos.';

  @override
  String get mobileField => 'Número de teléfono';

  @override
  String get mobileHint => '+91 987 654 3210';

  @override
  String get mobileHintFocused => '987 654 3210';

  @override
  String get showSecret => 'Mostrar código';

  @override
  String get hideSecret => 'Ocultar código';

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
  String get cartMoveFavourite => 'Mover a favoritos';

  @override
  String get cartEmpty => 'Tu carrito está vacío.';

  @override
  String get cartEstSubtotal => 'Subtotal estimado de productos';

  @override
  String get cartCurrentlyUnavailable => 'No disponible actualmente';

  @override
  String get cartSavedForLater =>
      'Los productos no disponibles se quedan en el carrito y se excluyen del total.';

  @override
  String get cartCheckoutAvailable => 'Comprar disponibles';

  @override
  String get cartSimilar => 'Ver productos similares';

  @override
  String cartUseStock(int count) {
    return 'Usar $count disponibles';
  }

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
  String arrivalMinutes(int n) {
    return 'Entregado en $n min';
  }

  @override
  String get orderSummaryTitle => 'Resumen del pedido';

  @override
  String get orderDiscount => 'Descuento en productos';

  @override
  String get orderPlacedAt => 'Pedido realizado';

  @override
  String get orderHelp => '¿Necesitas ayuda con tu pedido?';

  @override
  String get orderRepeat => 'Repetir pedido';

  @override
  String get orderRepeatHint => 'Elige productos y revisa el carrito';

  @override
  String get searchOrders => 'Buscar pedidos o productos';

  @override
  String get removeOrderHistory => 'Quitar del historial';

  @override
  String get clearOrderHistory => 'Borrar pedidos finalizados';

  @override
  String get removeHistoryPrompt =>
      '¿Quitar de Mis pedidos en este dispositivo? Los registros de la tienda y las facturas seguirán disponibles.';

  @override
  String get noOrdersFound => 'No hay pedidos coincidentes';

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

  @override
  String get redesignSplash => 'Productos esenciales, a domicilio.';

  @override
  String get redesignWelcome => 'Productos esenciales.';

  @override
  String get redesignEffortless => 'Sin complicaciones.';

  @override
  String get redesignDiscover => 'Descubre los productos';

  @override
  String get redesignDiscoverBody => 'Explora productos aprobados cerca de ti';

  @override
  String get redesignConfidence => 'Compra con confianza';

  @override
  String get redesignConfidenceBody =>
      'Precios claros y seguimiento del pedido';

  @override
  String get redesignGetStarted => 'Empezar';

  @override
  String get redesignBrowseGuest => 'Explorar como invitado';

  @override
  String get redesignWelcomeBack => 'Te damos la';

  @override
  String get redesignBack => 'bienvenida.';

  @override
  String get redesignLoginPrompt =>
      'Introduce tu número de móvil para continuar.';

  @override
  String get redesignMobile => 'Número de móvil';

  @override
  String get redesignSendOtp => 'Enviar código';

  @override
  String get redesignVerifyNumber => 'Verifica tu número';

  @override
  String get redesignCheckPhone => 'Revisa tu teléfono';

  @override
  String get redesignVerify => 'Verificar y continuar';

  @override
  String get redesignChangeNumber => 'Cambiar número de móvil';

  @override
  String get redesignContinueGuest => 'Continuar como invitado';

  @override
  String get redesignDeliveryLocation => 'Ubicación de entrega';

  @override
  String get redesignDeliveringTo => 'Entregando en';

  @override
  String get redesignWhereDelivery => '¿Dónde debemos entregar?';

  @override
  String get redesignPinHelp =>
      'Introduce tu código postal para comprobar si podemos entregar en tu dirección.';

  @override
  String get redesignServiceable => 'Buenas noticias, entregamos aquí.';

  @override
  String get redesignAddressHelp =>
      'Añade una dirección de entrega para continuar.';

  @override
  String get redesignAddDeliveryAddress => 'Añadir dirección de entrega';

  @override
  String get redesignEveryday => 'A diario';

  @override
  String get redesignEssentials => 'Productos esenciales';

  @override
  String get redesignStockUp => 'Abastécete de lo esencial.';

  @override
  String get redesignSearch => 'Buscar alimentos y productos esenciales';

  @override
  String get redesignExplore => 'Explora los pasillos';

  @override
  String get redesignExploreBody =>
      'Todos los productos esenciales, bien organizados.';

  @override
  String get redesignCategorySearch => 'Buscar una categoría';

  @override
  String get redesignBrowse => 'Explorar';

  @override
  String get redesignCurrentStore => 'Tienda actual';

  @override
  String redesignSave(String amount) {
    return 'Ahorra $amount';
  }

  @override
  String get redesignMyCart => 'Mi carrito';

  @override
  String get redesignBill => 'Resumen de compra';

  @override
  String get redesignCheckout => 'Continuar al pago';

  @override
  String redesignCheckoutStep(int step) {
    return 'PASO $step DE 3';
  }

  @override
  String get redesignReviewOrder => 'Revisar pedido';

  @override
  String get redesignEstimate => 'Entrega estimada';

  @override
  String get redesignEstimateBody =>
      'La tienda calcula la primera franja disponible. Es una estimación pendiente de confirmación.';

  @override
  String get redesignPaySecurely => 'Paga de forma segura';

  @override
  String get redesignPaymentPartner =>
      'Completa el pago con nuestro proveedor de pagos.';

  @override
  String get redesignAmountToPay => 'Importe a pagar';

  @override
  String get redesignOnlinePayment => 'Pago en línea';

  @override
  String get redesignPaymentOptions =>
      'UPI, tarjeta u otras opciones del proveedor.';

  @override
  String get redesignPaymentVerification =>
      'El pago se confirma cuando White Cloud lo verifica.';

  @override
  String get redesignSecurePage => 'Abrir página de pago segura';

  @override
  String get redesignAllSet => '¡Todo listo!';

  @override
  String get redesignConfirmedBody =>
      'Se ha confirmado tu pedido. Te mantendremos al tanto de su progreso.';

  @override
  String get redesignOrderReference => 'Referencia del pedido';

  @override
  String get redesignTrackOrder => 'Seguir pedido';

  @override
  String get redesignContinueShopping => 'Seguir comprando';

  @override
  String get redesignMyOrders => 'Mis pedidos';

  @override
  String get redesignAll => 'Todos';

  @override
  String get redesignActive => 'Activos';

  @override
  String get redesignCompleted => 'Completados';

  @override
  String get redesignViewInvoice => 'Ver factura';

  @override
  String get redesignOnItsWay => 'En camino';

  @override
  String get redesignEditProfile => 'Editar perfil';

  @override
  String get redesignVerifiedMobile => 'Móvil verificado';

  @override
  String get redesignLogOut => 'Cerrar sesión';

  @override
  String get redesignIngredients => 'Ingredientes y alérgenos';

  @override
  String get redesignIngredientsBody =>
      'Consulta la información aprobada de la etiqueta';

  @override
  String get redesignNutrition => 'Información nutricional';

  @override
  String get redesignStorage => 'Conservación y fabricante';

  @override
  String get redesignStorageBody => 'Datos del producto y del envase';

  @override
  String redesignItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artículos',
      one: '1 artículo',
    );
    return '$_temp0';
  }

  @override
  String redesignProductCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count productos',
      one: '1 producto',
    );
    return '$_temp0';
  }

  @override
  String get redesignEstimatedTotal => 'Total estimado';

  @override
  String get redesignPaid => 'Pagado';

  @override
  String get redesignOrderHold =>
      'Tu pedido está en espera. Consulta los detalles o contacta con soporte.';

  @override
  String get redesignCloudSupermarket => 'Cloud Supermarket';

  @override
  String get redesignBrowsingLabel => 'Explorando';

  @override
  String get redesignAllStores => 'Todas las tiendas · Ingresa PIN';

  @override
  String get redesignAllStoresShort => 'Todas las tiendas';

  @override
  String get redesignAllStoresNote =>
      'Mostrando productos de todas las tiendas. Ingresa tu código postal para ver el inventario local.';

  @override
  String get redesignBrowseAllStores => 'Ver todas las tiendas';

  @override
  String get auroraBrand => 'White Cloud';

  @override
  String get auroraSupermarket => 'Supermercado';

  @override
  String get auroraGreeting => 'Bienvenido a White Cloud';

  @override
  String auroraGreetingName(String name) {
    return 'Hola, $name!';
  }

  @override
  String get auroraGreetingBody => 'Llena tu cesta de frescura.';

  @override
  String get auroraHeroTitle => 'La frescura tiene una nueva';

  @override
  String get auroraHeroAccent => 'direcci?n.';

  @override
  String get auroraHeroBody =>
      'Lo esencial de cada d?a con la magia de White Cloud.';

  @override
  String get auroraExplore => 'Explorar';

  @override
  String get auroraFarmTitle => 'Selecci?n fresca';

  @override
  String get auroraFarmBody => 'Explora frutas y verduras.';

  @override
  String get auroraPicked => 'Elegidos para ti';

  @override
  String get auroraBreakfastTitle => 'Para el desayuno';

  @override
  String get auroraBreakfastBody => 'Empieza el d?a con frescura.';

  @override
  String get auroraQuickActions => 'Accesos r?pidos';

  @override
  String get auroraStockTitle => 'Abastece y ahorra';

  @override
  String get auroraStockBody => 'Explora los b?sicos de despensa.';

  @override
  String get cartPendingTitle => 'Tus productos est?n guardados';

  @override
  String get cartPendingBody =>
      'Un pedido en l?nea espera el pago o la confirmaci?n final. Rean?dalo o canc?lalo desde el pedido. Los productos no comprados siguen en tu cesta.';

  @override
  String get cartResumeOrder => 'Ver pedido pendiente';

  @override
  String get checkoutPaymentMethod => 'M?todo de pago';

  @override
  String get checkoutCashOnDelivery => 'Pago en efectivo al recibir';

  @override
  String get checkoutCashOnDeliveryBody =>
      'Paga al repartidor cuando llegue tu pedido.';

  @override
  String get checkoutPlaceCod => 'Realizar pedido ? Pago al recibir';

  @override
  String get checkoutCodUnavailable =>
      'El pago al recibir no est? disponible para esta tienda o importe. Revisa tu pedido.';

  @override
  String get noticeDeliveryRescheduled =>
      'Se ha reprogramado tu entrega. Consulta el nuevo horario en tu pedido.';

  @override
  String get supportChatYou => 'T?';

  @override
  String get supportChatTeam => 'Soporte de White Cloud';

  @override
  String get cloudNameHint => 'Este nombre aparece en tu cuenta.';

  @override
  String get cloudPin => 'Código postal de 6 dígitos';

  @override
  String get cloudRecipient => 'Datos del destinatario';

  @override
  String get cloudRecipientHint => 'Etiqueta, nombre y teléfono';

  @override
  String get cloudNotes => 'Notas de entrega';

  @override
  String get cloudNotesHint => 'Referencia e instrucciones (opcional)';

  @override
  String get cloudSaveAddress => 'Guardar dirección';

  @override
  String get cloudNotifications => 'Notificaciones';

  @override
  String get cloudAlerts => 'Avisos en el teléfono';

  @override
  String get cloudRequested => 'Se solicitaron avisos en este dispositivo';

  @override
  String get cloudPush => 'Recibe notificaciones en este dispositivo.';

  @override
  String get cloudUnavailable =>
      'Los avisos no están disponibles en esta versión. Tu bandeja sigue funcionando.';

  @override
  String get cloudDisable => 'Desactivar';

  @override
  String get cloudEnable => 'Activar';

  @override
  String get cloudNoAlerts => 'Aún no hay notificaciones';

  @override
  String get cloudOrderUpdates =>
      'Aquí aparecerán las novedades de tus pedidos.';

  @override
  String get appearancePreferences => 'Preferencias';

  @override
  String get appearanceTitle => 'Apariencia';

  @override
  String get appearanceBody =>
      'Elige cómo se ve White Cloud en este dispositivo.';

  @override
  String get appearanceLight => 'Claro';

  @override
  String get appearanceDark => 'Oscuro';

  @override
  String get appearanceSystem => 'Predeterminado del sistema';

  @override
  String get appearanceSwitchLight => 'Cambiar al modo claro';

  @override
  String get appearanceSwitchDark => 'Cambiar al modo oscuro';

  @override
  String get appearanceSaveFailed =>
      'No se pudo guardar la preferencia. Inténtalo de nuevo.';

  @override
  String get appearanceLightHint => 'Fondos claros y texto oscuro';

  @override
  String get appearanceDarkHint => 'Fondos oscuros y contraste suave';

  @override
  String get appearanceSystemHint => 'Seguir la apariencia del dispositivo';

  @override
  String get preferencesSummary => 'Apariencia y notificaciones';

  @override
  String get preferencesAppearanceSummary =>
      'Claro, oscuro, predeterminado del sistema';

  @override
  String get preferencesNotificationsSummary =>
      'Gestionar preferencias de notificaciones';

  @override
  String get notificationStayConnected => 'Mantente conectado';

  @override
  String get notificationOptionalIntro =>
      'Elige cómo recibir mensajes opcionales de White Cloud.';

  @override
  String get notificationPushLabel => 'Notificaciones push';

  @override
  String get notificationPushHint => 'Avisos opcionales en tu dispositivo';

  @override
  String get notificationSmsLabel => 'SMS';

  @override
  String get notificationSmsHint => 'Avisos opcionales por mensaje de texto';

  @override
  String get notificationEmailLabel => 'Correo electrónico';

  @override
  String get notificationEmailHint =>
      'Avisos opcionales por correo electrónico';

  @override
  String get notificationDeviceSection => 'En este dispositivo';

  @override
  String get notificationDeviceHint =>
      'Permite alertas en este dispositivo, independientemente de los mensajes opcionales.';

  @override
  String get notificationAllUpdates => 'Todas';

  @override
  String get notificationUnread => 'Sin leer';

  @override
  String get notificationEarlier => 'Avisos anteriores';

  @override
  String get notificationNoMatching =>
      'No hay avisos coincidentes en las notificaciones cargadas.';

  @override
  String get notificationRefresh => 'Actualizar';

  @override
  String get notificationLoadMore => 'Cargar más';

  @override
  String get notificationMarkRead => 'Marcar como leído';

  @override
  String get notificationInvoiceHint =>
      'La factura de tu pedido está disponible.';

  @override
  String get notificationDeliveredHint => 'Tu compra ha llegado.';

  @override
  String get notificationDispatchedHint => 'Tu pedido está en camino.';

  @override
  String get notificationConfirmedHint => 'Hemos recibido tu pedido.';

  @override
  String get welcomeMascotBack => 'Te damos la bienvenida a White Cloud.';

  @override
  String get welcomeMascotPrompt => '¿Qué productos frescos buscas hoy?';

  @override
  String get welcomeMascotShop => 'Empezar a comprar';

  @override
  String get similarProducts => 'Productos similares';

  @override
  String get similarProductsBody =>
      'Desliza para ver opciones similares y otras recomendaciones';

  @override
  String get pickTune => 'Personalizar';

  @override
  String get pickChoose => 'Elige tus categorías favoritas';

  @override
  String get pickIntro => 'Elige categorías para ver más de lo que te gusta.';

  @override
  String get pickRestore => 'Restaurar sugerencias ocultas';

  @override
  String get pickHide => 'Ocultar esta sugerencia';

  @override
  String get pickFavourite => 'En tus favoritos';

  @override
  String get pickList => 'En tu lista';

  @override
  String get pickPurchased => 'Ya lo compraste';

  @override
  String get pickPreferred => 'Categoría elegida';

  @override
  String get pickRecent => 'Visto recientemente';

  @override
  String get pickInterest => 'Según tu actividad';

  @override
  String get pickCategory => 'Categoría que exploraste';

  @override
  String get pickPreferences => 'Configurar personalización';

  @override
  String get feedForYou => 'Recomendado para ti';

  @override
  String get feedEnd => 'Has llegado al final. Actualiza para descubrir más.';

  @override
  String get feedPersonalization => 'Recomendaciones personalizadas';

  @override
  String get feedPrivacyBody =>
      'Usa tu actividad, compras recientes, favoritos, listas y categorías elegidas para recomendar productos. Al desactivar esta opción se borran tu actividad y tus preferencias de recomendaciones en este dispositivo. Se conservan tus listas y favoritos.';

  @override
  String get feedClear => 'Borrar intereses de navegación';

  @override
  String get feedClearBody =>
      'Borra los productos vistos y la actividad de navegación. Se conservan tus categorías elegidas, sugerencias ocultas, compras y productos guardados.';

  @override
  String get comboManufacturer => 'Paquete m?ltiple';

  @override
  String get comboCustom => 'Combo';

  @override
  String get comboPromotion => 'Oferta especial';

  @override
  String get comboPreassembled => 'Paquete de regalo';

  @override
  String get comboContents => 'Incluido en este combo';

  @override
  String get buyAgain => 'Comprar de nuevo';

  @override
  String get myFavourites => 'Favoritos';

  @override
  String get shoppingLists => 'Listas de compras';

  @override
  String get recentViews => 'Vistos recientemente';

  @override
  String get myShopping => 'Mis compras';

  @override
  String get newShoppingList => 'Nueva lista';

  @override
  String get listName => 'Nombre de la lista';

  @override
  String get listExists => 'Elige otro nombre';

  @override
  String get deleteListPrompt =>
      '¿Eliminar esta lista y sus productos guardados?';

  @override
  String get saveToList => 'Guardar en lista';

  @override
  String get addFavourite => 'Añadir a favoritos';

  @override
  String get removeFavourite => 'Quitar de favoritos';

  @override
  String get emptyFavourites =>
      'Toca el corazón de un producto para guardarlo aquí.';

  @override
  String get emptyList =>
      'Abre un producto y toca el icono de lista para guardarlo aquí.';

  @override
  String get emptyPurchases =>
      'Aquí aparecerán los productos de tus ?ltimos cinco pedidos entregados.';

  @override
  String get emptyRecent => 'Aquí aparecerán los productos que abras.';

  @override
  String get disabledRecent =>
      'El historial está desactivado en tus preferencias de personalización.';

  @override
  String get savedLocal => 'Guardado en este dispositivo';

  @override
  String get saveItemsFailed =>
      'No se pudieron guardar los cambios. Inténtalo de nuevo.';

  @override
  String get zoomPhoto => 'Ampliar foto del producto';

  @override
  String get giftPacks => 'Cestas de regalo';

  @override
  String get comboOverlap =>
      'La cesta contiene el mismo producto por separado y en un combo. Elimina uno antes de pagar.';

  @override
  String get categoryDairyBakery => 'Lácteos y panadería';

  @override
  String get categoryStaplesPantry => 'Despensa y básicos';

  @override
  String get categorySpreadsBeverages => 'Untables y bebidas';

  @override
  String get categoryFreshProduce => 'Frutas y verduras';

  @override
  String get categorySnacksDryFruits => 'Aperitivos y frutos secos';

  @override
  String get categoryHomeKitchen => 'Hogar y cocina';

  @override
  String get categoryPersonalCare => 'Cuidado personal';

  @override
  String get categoryStationeryOffice => 'Papelería y oficina';

  @override
  String get categoryAdhesives => 'Adhesivos';

  @override
  String get stateMissingProduct => 'Falta un producto';

  @override
  String get stateWrongProduct => 'Producto incorrecto';

  @override
  String get stateDamagedGoods => 'Productos dañados';

  @override
  String get statePayment => 'Pago';

  @override
  String get stateDelivery => 'Entrega';

  @override
  String get stateCancellation => 'Cancelación';

  @override
  String get stateRefund => 'Reembolso';

  @override
  String get stateProductReturn => 'Devolución';

  @override
  String get stateOpen => 'Abierto';

  @override
  String get stateUnderReview => 'En revisión';

  @override
  String get stateAwaitingYourReply => 'Esperando tu respuesta';

  @override
  String get stateProposedSolution => 'Solución propuesta';

  @override
  String get stateEscalated => 'Derivado a un especialista';

  @override
  String get stateResolved => 'Resuelto';

  @override
  String get stateClosed => 'Cerrado';

  @override
  String get stateApproved => 'Aprobado';

  @override
  String get stateCollected => 'Recogido';

  @override
  String get stateReceived => 'Recibido';

  @override
  String get stateReviewed => 'Revisado';

  @override
  String get stateCancelled => 'Cancelado';

  @override
  String get statePending => 'Pendiente';

  @override
  String get stateFailed => 'Fallido';

  @override
  String get statePaid => 'Pagado';

  @override
  String get stateExpired => 'Caducado';

  @override
  String get stateVoided => 'Anulado';

  @override
  String get stateRefundPending => 'Reembolso pendiente';

  @override
  String get statePartiallyRefunded => 'Reembolso parcial';

  @override
  String get stateRefunded => 'Reembolsado';

  @override
  String get stateRefundFailed => 'Error de reembolso';

  @override
  String get statePaymentDue => 'Pago pendiente';

  @override
  String get statePaymentCollectionFailed => 'Error de cobro';

  @override
  String get stateRequested => 'Solicitado';

  @override
  String get stateProcessing => 'En proceso';

  @override
  String get stateSettled => 'Liquidado';

  @override
  String get stateCash => 'Efectivo';

  @override
  String get displayChooseProductsAndReturnQuantities =>
      'Elige los productos y las cantidades que quieres devolver';

  @override
  String get displayReturnsAreAvailableAfterDelivery =>
      'Puedes solicitar una devolución después de la entrega.';

  @override
  String get displayLocalTest => 'Prueba local';

  @override
  String get displayTestDataOnlyUnverified => 'Datos de prueba sin verificar';

  @override
  String get displayIndia => 'India';

  @override
  String get displayFront => 'Frente';

  @override
  String get displayBack => 'Reverso';

  @override
  String get displayPack => 'paquete';

  @override
  String get displayPieces => 'unidades';

  @override
  String get displayKilogram => 'kg';

  @override
  String get displayGram => 'g';

  @override
  String get displayLitre => 'l';

  @override
  String get displayMillilitre => 'ml';

  @override
  String get itemTomatoPickle => 'Encurtido de tomate';

  @override
  String get itemVathaKulambuRicePaste => 'Pasta para arroz Vatha Kulambu';

  @override
  String get itemChocolate => 'Chocolate';

  @override
  String get itemAntisepticLiquid => 'Líquido antiséptico';

  @override
  String get itemWildForestHoney => 'Miel silvestre';

  @override
  String get itemCowGhee => 'Ghee de vaca';

  @override
  String get itemMasalaWafers => 'Patatas fritas masala';

  @override
  String get itemSaltedWafers => 'Patatas fritas con sal';

  @override
  String get itemSaltedChips => 'Patatas fritas saladas';

  @override
  String get itemChilliAndLemon => 'Chile y limón';

  @override
  String get itemMintChips => 'Patatas fritas con menta';

  @override
  String get itemMasalaSnack => 'Aperitivo masala';

  @override
  String get itemKeralaBananaChipsWithSpices =>
      'Chips de plátano de Kerala con especias';

  @override
  String get itemClassicBiscuits => 'Galletas clásicas';

  @override
  String get itemChocolateCoatedBiscuits => 'Galletas bañadas en chocolate';

  @override
  String get itemSandalwoodSoap => 'Jabón de sándalo';

  @override
  String get itemToothpaste => 'Pasta dental';

  @override
  String get itemHerbalToothpaste => 'Pasta dental de hierbas';

  @override
  String get itemToothpasteForChildren => 'Pasta dental infantil';

  @override
  String get itemStrawberryToothpasteForChildren =>
      'Pasta dental infantil de fresa';

  @override
  String get itemMouthwash => 'Enjuague bucal';

  @override
  String get itemPeppermintMouthwash => 'Enjuague bucal de menta';

  @override
  String get itemToothPowder => 'Polvo dental';

  @override
  String get itemCharcoalToothpaste => 'Pasta dental de carbón';

  @override
  String get itemSkinCareSoap => 'Jabón para el cuidado de la piel';

  @override
  String get itemHandWashRefill => 'Recarga de jabón de manos';

  @override
  String get itemLiquidHandWash => 'Jabón líquido de manos';

  @override
  String get itemToiletCleaner => 'Limpiador de inodoros';

  @override
  String get itemCreamSoap => 'Jabón en crema';

  @override
  String get itemSerumSoap => 'Jabón con sérum';

  @override
  String get itemDeodorantSpray => 'Desodorante en aerosol';

  @override
  String get itemChaatMasala => 'Chaat masala';

  @override
  String get itemCholeMasala => 'Chole masala';

  @override
  String get itemDryMangoPowder => 'Mango seco en polvo';

  @override
  String get itemGaramMasala => 'Garam masala';

  @override
  String get itemSaffron => 'Azafrán';

  @override
  String get itemSambarPowder => 'Sambar en polvo';

  @override
  String get itemShahiBiryaniMasala => 'Masala para biryani shahi';

  @override
  String get itemCheddarCheeseFlavouredFoxNuts =>
      'Semillas de loto con sabor a queso cheddar';

  @override
  String get itemBodySpray => 'Espray corporal';

  @override
  String get itemSpecialBasmatiRiceForBiryani =>
      'Arroz basmati especial para biryani';

  @override
  String get itemDetergentPowder => 'Detergente en polvo';

  @override
  String get itemGheePouch => 'Bolsa de ghee';

  @override
  String get itemCashewBiscuits => 'Galletas de anacardo';

  @override
  String get itemBhujiaSev => 'Bhujia sev';

  @override
  String get itemTwinPack => 'Paquete doble';

  @override
  String get itemGelToothpaste => 'Gel dental';

  @override
  String get itemAntiHairFallShampoo => 'Champú anticaída';

  @override
  String get itemFootCareCream => 'Crema para pies';

  @override
  String get itemGentleBabyShampoo => 'Champú suave para bebés';

  @override
  String get itemNeemFaceWash => 'Limpiador facial de neem';

  @override
  String get itemAmlaJuice => 'Zumo de amla';

  @override
  String get itemStrawberryCornFlakes => 'Copos de maíz con fresa';

  @override
  String get itemSoap => 'Jabón';

  @override
  String get itemSpecialMasalaNoodles => 'Fideos masala especiales';

  @override
  String get itemCheesePasta => 'Pasta con queso';

  @override
  String get itemCheeseAndTomatoPasta => 'Pasta con queso y tomate';

  @override
  String get itemVegetableWheatNoodles => 'Fideos de trigo con verduras';

  @override
  String get itemDarkSoySauce => 'Salsa de soja oscura';

  @override
  String get itemCheeseWafer => 'Barquillo de queso';

  @override
  String get itemAlmondAndAmlaHairOil => 'Aceite capilar de almendra y amla';

  @override
  String get itemCoffeePouch => 'Bolsa de café';

  @override
  String get itemMosquitoRepellentGel => 'Gel repelente de mosquitos';

  @override
  String get itemJaggeryPowder => 'Azúcar de caña sin refinar en polvo';

  @override
  String get itemSeaMineralHandWash => 'Jabón de manos con minerales marinos';

  @override
  String get itemBasmatiRice => 'Arroz basmati';

  @override
  String get itemChocolateBiscuits => 'Galletas de chocolate';

  @override
  String get itemGlucoseBiscuits => 'Galletas de glucosa';

  @override
  String get itemMarieBiscuits => 'Galletas María';

  @override
  String get itemSoapValuePack => 'Paquete de ahorro de jabón';

  @override
  String get itemAppleDrink => 'Bebida de manzana';

  @override
  String get itemPureCTCTea => 'Té CTC puro';

  @override
  String get itemMouthFreshener => 'Refrescante bucal';

  @override
  String get itemLiquidDetergentForFrontLoadingMachines =>
      'Detergente líquido para lavadoras de carga frontal';

  @override
  String get itemLiquidDetergentForTopLoadingMachines =>
      'Detergente líquido para lavadoras de carga superior';

  @override
  String get itemWater => 'Agua';

  @override
  String get itemMixOfSevenSeedsAndNuts =>
      'Mezcla de siete semillas y frutos secos';

  @override
  String get itemCardamomTea => 'Té de cardamomo';

  @override
  String get itemSesameOil => 'Aceite de sésamo';

  @override
  String get itemMasalaNoodles => 'Fideos masala';

  @override
  String get itemPeppermintToothpaste => 'Pasta dental de menta';

  @override
  String get itemSachet => 'Sobre';

  @override
  String get itemStainRemovalPowder => 'Quitamanchas en polvo';

  @override
  String get itemDishwashingLiquidRefill => 'Recarga de lavavajillas líquido';

  @override
  String get itemLemonDishwashingLiquid => 'Lavavajillas líquido de limón';

  @override
  String get itemLavenderFloorCleaner => 'Limpiador de suelos de lavanda';

  @override
  String get itemLemonFloorCleaner => 'Limpiador de suelos de limón';

  @override
  String get itemEnglishRoseBodyLotion => 'Loción corporal de rosa inglesa';

  @override
  String get alertsPermissionDenied =>
      'Las notificaciones están desactivadas en los ajustes del dispositivo.';

  @override
  String get alertsSignIn => 'Inicia sesión para cambiar las alertas.';

  @override
  String get alertsEnabled => 'Alertas activadas.';

  @override
  String get alertsDisabled => 'Alertas desactivadas.';

  @override
  String get alertsUpdateFailed =>
      'No se pudieron actualizar las alertas. Inténtalo de nuevo.';

  @override
  String get inboxReadFailed =>
      'No se pudo marcar como leído. Inténtalo de nuevo.';
}
