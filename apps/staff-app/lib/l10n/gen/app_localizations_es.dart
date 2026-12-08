// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'White Cloud Staff';

  @override
  String get homeTitle => 'Inicio';

  @override
  String get homeWelcome => 'Te damos la bienvenida a White Cloud';

  @override
  String get homeSubtitle => 'Un punto de partida listo para producción.';

  @override
  String get homeCounterSubtitle => 'Un ejemplo simple de estado síncrono.';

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
    return 'Has presionado el botón $_temp0';
  }

  @override
  String get postsTitle => 'Publicaciones';

  @override
  String get postDetailTitle => 'Detalle de la publicación';

  @override
  String postAuthor(int userId) {
    return 'Autor #$userId';
  }

  @override
  String get retry => 'Reintentar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get comingSoon => 'Próximamente.';

  @override
  String get emptyPosts => 'Aún no hay publicaciones para mostrar.';

  @override
  String routeNotFound(String location) {
    return 'Página no encontrada: $location';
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
  String get loginSubtitle => 'Inicia sesión para continuar.';

  @override
  String get emailLabel => 'Correo';

  @override
  String get emailInvalid => 'Ingresa un correo válido.';

  @override
  String get passwordLabel => 'Contraseña';

  @override
  String get passwordTooShort => 'La contraseña es demasiado corta.';

  @override
  String get loginButton => 'Iniciar sesión';

  @override
  String get logout => 'Cerrar sesión';

  @override
  String get logoutConfirmTitle => '¿Cerrar sesión?';

  @override
  String get logoutConfirmMessage => 'Tendrás que iniciar sesión de nuevo.';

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
  String get componentsFeedback => 'Retroalimentación';

  @override
  String get componentsData => 'Visualización de datos';

  @override
  String get componentsCardExample =>
      'Las tarjetas agrupan contenido relacionado.';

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
  String get staffRole => 'Personal';

  @override
  String get staffOperations => 'Operaciones del personal';

  @override
  String workspaceWelcome(String name) {
    return 'Te damos la bienvenida, $name';
  }

  @override
  String get workspaceReceiving =>
      'Recibe y verifica las existencias entrantes.';

  @override
  String get workspacePicking =>
      'Recoge productos y prepara pedidos para la entrega.';

  @override
  String get workspaceRider => 'Verifica bolsas y completa entregas.';

  @override
  String get workspaceCallDesk => 'Ayuda a los clientes a pedir por teléfono.';

  @override
  String get workspaceManager =>
      'Revisa incidencias y decisiones de inventario.';

  @override
  String get workspaceAdmin => 'Consulta tu asignación en la plataforma.';

  @override
  String get staffLoginName => 'Usuario del personal';

  @override
  String get staffLoginNameInvalid => 'Introduce tu usuario del personal.';

  @override
  String get staffPasswordRequired => 'Introduce tu contraseña.';

  @override
  String get staffMfaCode => 'Código del autenticador';

  @override
  String get staffMfaHint =>
      'Si tu cuenta usa MFA, introduce el código de seis dígitos de tu aplicación de autenticación.';

  @override
  String get staffMfaInvalid => 'Introduce el código de seis dígitos.';

  @override
  String get staffUseAuthenticator => 'Usar un código del autenticador';

  @override
  String get staffCredentialsRejected =>
      'No se pudo iniciar sesión. Comprueba tus credenciales y el código si es obligatorio.';

  @override
  String get staffThrottled =>
      'Demasiados intentos. Espera cinco minutos e inténtalo de nuevo.';

  @override
  String get staffApiRequired =>
      'Configura la dirección de la API de White Cloud para esta versión.';

  @override
  String get staffMfaVerified => 'Autenticador verificado';

  @override
  String get staffRestoring => 'Verificando la sesión';

  @override
  String get staffChooseWorkspace => 'Elegir espacio de trabajo';

  @override
  String get staffAssignmentChanged => 'Esta asignación ya no está disponible.';

  @override
  String get staffNoAssignments =>
      'Esta cuenta no tiene espacios de trabajo asignados.';

  @override
  String get staffAssignedStore => 'Tienda asignada';

  @override
  String get staffStoreActive => 'Activa';

  @override
  String get staffStoreInactive => 'Inactiva';

  @override
  String get staffPickingSafetyHold =>
      'Retención de seguridad. La preparación y el embalaje están en pausa.';

  @override
  String staffPickScanCustody(int held, int unpicked, int dispatched) {
    return 'En custodia: $held · Devuelto: $unpicked · Despachado: $dispatched';
  }

  @override
  String get staffExpires => 'Vence';

  @override
  String get staffSearchOptions => 'Buscar';

  @override
  String get staffVariant => 'Variante';

  @override
  String get staffNetQuantity => 'Cantidad neta';

  @override
  String get staffQuantityUnit => 'Unidad de cantidad neta';

  @override
  String get staffPackagedFood => 'Alimento envasado';

  @override
  String get staffManufacturer => 'Fabricante';

  @override
  String get staffImporter => 'Importador';

  @override
  String get staffOrigin => 'País de origen';

  @override
  String get staffStorageInstructions => 'Instrucciones de conservación';

  @override
  String get staffConsumerCare => 'Atención al consumidor';

  @override
  String get staffIngredients => 'Ingredientes';

  @override
  String get staffNutrition => 'Nutrición';

  @override
  String get staffNutritionBasis => 'Base nutricional';

  @override
  String get staffServingSize => 'Tamaño de la porción';

  @override
  String get staffAllergens => 'Alérgenos';

  @override
  String get staffMayContain => 'Puede contener';

  @override
  String get staffVegDeclaration => 'Declaración vegetariana';

  @override
  String get staffLabelDeclarations => 'Declaraciones de la etiqueta';

  @override
  String get staffProductImage => 'Foto del producto';

  @override
  String get staffDraftClassification => 'Proveedor y clasificación';

  @override
  String get staffProductCategory => 'Categoría de producto';

  @override
  String get staffTaxClassification => 'Clasificación fiscal';

  @override
  String get staffRequestDraftReview => 'Enviar borrador a revisión';

  @override
  String get staffYes => 'Sí';

  @override
  String get staffNo => 'No';

  @override
  String get staffDeclared => 'Capturar declaración impresa';

  @override
  String get staffNotDeclared => 'No declarado';

  @override
  String get staffNotApplicable => 'No aplicable';

  @override
  String get staffUncaptured => 'Sin capturar';

  @override
  String get staffNutritionEntries =>
      'Nombre | valor | unidad | % VRN opcional. Separa las entradas con punto y coma.';

  @override
  String get staffListEntries => 'Separa las entradas con punto y coma.';

  @override
  String get staffInventoryExceptions => 'Excepciones de inventario';

  @override
  String get staffInventoryCounts => 'Revisión de recuentos';

  @override
  String get staffInventoryDecisions => 'Decisiones de inventario';

  @override
  String get staffAcknowledgeException => 'Acusar recibo';

  @override
  String get staffRequestRecount => 'Solicitar recuento';

  @override
  String get staffApproveAction => 'Aprobar';

  @override
  String get staffRejectAction => 'Rechazar';

  @override
  String get staffCaptureOfflineLabel => 'Capturar etiqueta para sincronizar';

  @override
  String get staffExportBagLabel => 'Exportar etiqueta PDF';

  @override
  String staffPendingPhotos(int count) {
    return 'Fotos de etiquetas pendientes: $count';
  }

  @override
  String get staffAssistedMonitoring => 'Cargar sesiones y pedidos asistidos';

  @override
  String staffAssistedLimits(int minutes, Object amount, Object door) {
    return 'Sesiones de $minutes minutos · Límite $amount · $door';
  }

  @override
  String get staffAtDoorEnabled => 'Pago en puerta disponible';

  @override
  String get staffAtDoorDisabled => 'Pago en puerta no disponible';

  @override
  String get staffActiveCall => 'Sesión asistida activa';

  @override
  String get staffPaymentLink => 'Enlace de pago';

  @override
  String get staffReturnHandoff => 'Recibir una bolsa devuelta';

  @override
  String get staffReviewReturn =>
      'Revisar las unidades devueltas para custodia bloqueada';

  @override
  String get staffConfirmReturnReview =>
      'Confirmar la revisión de soporte y cerrar la devolución';

  @override
  String get staffCallRecipient => 'Llamar al destinatario';

  @override
  String get staffAttempt => 'Intento de entrega';

  @override
  String get staffBagsReturned => 'Bolsas devueltas';

  @override
  String get staffAuthorizeReattempt => 'Autorizar otro intento';

  @override
  String get staffReattemptAuthorized => 'La gerencia autorizó otro intento';

  @override
  String get staffCashSettlements => 'Liquidaciones de efectivo';

  @override
  String get staffDraftHistory => 'Historial de borradores';

  @override
  String get staffReceiptHistory => 'Recepciones recientes';

  @override
  String staffReceiptCustody(int lots, int blocked) {
    return '$lots lotes · $blocked unidades bloqueadas';
  }

  @override
  String get staffGlobal => 'Asignación global';

  @override
  String get staffReceiver => 'Recepción';

  @override
  String get staffPicker => 'Preparación y embalaje';

  @override
  String get staffRider => 'Reparto';

  @override
  String get staffCallDesk => 'Atención telefónica';

  @override
  String get staffManager => 'Operaciones de tienda';

  @override
  String get staffSuperAdmin => 'Superadministración';

  @override
  String get staffChangeWorkspace => 'Cambiar espacio de trabajo';

  @override
  String get staffWorkQueue => 'Cola de trabajo';

  @override
  String get staffNoWork => 'No hay trabajo en esta cola.';

  @override
  String get staffReload => 'Volver a cargar';

  @override
  String get staffTasks => 'Tareas de preparación';

  @override
  String get staffDeliveries => 'Tareas de reparto';

  @override
  String get staffClaim => 'Tomar tarea';

  @override
  String get staffAccept => 'Aceptar asignación';

  @override
  String get staffConfirm => 'Confirmar';

  @override
  String get staffScanBag => 'Registrar código de bolsa';

  @override
  String get staffBagCode => 'Código de la bolsa';

  @override
  String get staffDispatch => 'Confirmar despacho';

  @override
  String get staffCollectionDue => 'Importe pendiente';

  @override
  String get staffCollectCash => 'Confirmar cobro exacto en efectivo';

  @override
  String get staffCashPrompt =>
      'Cuenta el efectivo y confirma que coincide con el importe mostrado.';

  @override
  String get staffRequestProof => 'Enviar código de entrega';

  @override
  String get staffVerifyProof => 'Verificar código de entrega';

  @override
  String get staffDeliveryCode => 'Código de entrega del destinatario';

  @override
  String get staffReportFailure => 'Notificar entrega fallida';

  @override
  String get staffFailures => 'Selecciona un motivo';

  @override
  String get staffEnterBarcode => 'Código de barras';

  @override
  String get staffLookup => 'Buscar código de barras';

  @override
  String get staffInvalidBarcode =>
      'Introduce un código en el formato seleccionado.';

  @override
  String get staffSaveDraft => 'Guardar borrador sin conexión';

  @override
  String get staffSync => 'Sincronizar borradores';

  @override
  String get staffSavedDrafts => 'Borradores guardados';

  @override
  String get staffLocalDraft => 'Borrador local';

  @override
  String get staffPendingUpload => 'Carga pendiente';

  @override
  String get staffSyncing => 'Sincronizando';

  @override
  String get staffAccepted => 'Aceptado';

  @override
  String get staffConflict => 'Conflicto';

  @override
  String get staffSyncFailed => 'Error de sincronización';

  @override
  String get staffReviewRequired => 'Requiere revisión';

  @override
  String get staffDraftReference => 'Referencia del borrador';

  @override
  String get staffResumeDraft => 'Abrir borrador';

  @override
  String get staffTrustTier => 'Nivel de confianza';

  @override
  String get staffNoMatch =>
      'No hay coincidencias. Puedes guardar un borrador sin verificar.';

  @override
  String get staffBarcodeScheme => 'Tipo de código';

  @override
  String get staffPickScan => 'Confirmar recogida';

  @override
  String get staffSku => 'Referencia de SKU';

  @override
  String get staffLot => 'Referencia de lote';

  @override
  String get staffBin => 'Referencia de ubicación';

  @override
  String get staffQuantity => 'Cantidad';

  @override
  String get staffPickRemaining => 'Pendiente de recoger';

  @override
  String get staffPaymentCollection => 'Cobro del pago';

  @override
  String get staffDeliveryProof => 'Confirmación de entrega';

  @override
  String get staffAssistedCart => 'Carrito del cliente';

  @override
  String get staffAssistedReadBack =>
      'Cotización y confirmación con el cliente';

  @override
  String get staffShortPick => 'Notificar faltante';

  @override
  String get staffScanRef => 'Referencia de escaneo confirmado';

  @override
  String get staffNewBag => 'Crear bolsa';

  @override
  String get staffPack => 'Completar embalaje';

  @override
  String get staffAddToBag => 'Añadir artículos a la bolsa';

  @override
  String get staffSealBag => 'Sellar bolsa';

  @override
  String get staffUnpick => 'Retirar artículos preparados';

  @override
  String get staffAssignedStock => 'Existencias asignadas';

  @override
  String get staffOrderReference => 'Referencia del pedido';

  @override
  String get staffTaskReference => 'Referencia de la tarea';

  @override
  String get staffUnknownWork =>
      'La operación no está disponible en el estado actual.';

  @override
  String get staffPhone => 'Teléfono del cliente con prefijo internacional';

  @override
  String get staffLookupCustomer => 'Buscar cliente';

  @override
  String get staffConsent => 'Registrar identidad y consentimiento';

  @override
  String get staffConfirmIdentity => 'Confirmé la identidad del cliente';

  @override
  String get staffConfirmConsent =>
      'El cliente aceptó realizar el pedido asistido';

  @override
  String get staffCallReference => 'Referencia de llamada';

  @override
  String get staffChooseAddress => 'Elegir dirección guardada';

  @override
  String get staffQuote => 'Consultar cotización vigente';

  @override
  String get staffOrderPlace => 'Confirmar y realizar pedido';

  @override
  String get staffHostedLink => 'Enviar enlace de pago seguro';

  @override
  String get staffPayDoor => 'Pagar en la entrega';

  @override
  String get staffReadBack =>
      'Leí los artículos, el total y la estimación de entrega y el cliente los confirmó';

  @override
  String get staffAddItem => 'Indicar cantidad del artículo';

  @override
  String get staffRemoveItem => 'Quitar artículo';

  @override
  String get staffSessionExpired =>
      'La sesión asistida caducó. Vuelve a buscar al cliente.';

  @override
  String get staffGetCatalogue => 'Ver catálogo de la tienda';

  @override
  String get staffApprovedEvidenceId => 'Referencia de evidencia cargada';

  @override
  String get staffLots => 'Lotes de existencias';

  @override
  String get staffReceipt => 'Registrar recepción';

  @override
  String get staffReceiptBlocked =>
      'Las existencias recibidas quedan bloqueadas hasta su verificación autorizada.';

  @override
  String get staffSupplier => 'Referencia del proveedor';

  @override
  String get staffVersion => 'Referencia de versión aprobada';

  @override
  String get staffBatch => 'Número de lote';

  @override
  String get staffPrintedMrp => 'Precio impreso en paise';

  @override
  String get staffExpiry => 'Fecha de vencimiento (AAAA-MM-DD)';

  @override
  String get staffManufactured => 'Fecha de fabricación (AAAA-MM-DD)';

  @override
  String get staffPurchase => 'Referencia de compra';

  @override
  String get staffCount => 'Recuento';

  @override
  String get staffObserved => 'Unidades observadas';

  @override
  String get staffRemarks => 'Observaciones';

  @override
  String get staffDamage => 'Notificar daño';

  @override
  String get staffReason => 'Motivo';

  @override
  String get staffRecount => 'Volver a contar';

  @override
  String get staffCountReference => 'Referencia del recuento';

  @override
  String get staffOperationalPending =>
      'Esta asignación no tiene acciones operativas en la aplicación del personal.';

  @override
  String get staffConflictMessage =>
      'El servidor rechazó un cambio desactualizado o en conflicto. Actualiza los datos antes de reintentar.';

  @override
  String get staffForbidden =>
      'La operación no está disponible para esta asignación.';

  @override
  String get staffInvalidInput => 'Comprueba el valor e inténtalo de nuevo.';

  @override
  String get staffRetryUncertain =>
      'No se pudo confirmar el resultado. El mismo intento conserva su identificador de solicitud.';

  @override
  String get staffProductName => 'Nombre del producto';

  @override
  String get staffProductBrand => 'Marca del producto';

  @override
  String get staffConfirmField => 'Confirmar campo observado';

  @override
  String get staffAttachEvidence => 'Adjuntar evidencia';

  @override
  String get staffEditDraft => 'Editar borrador';

  @override
  String get staffSubmitDraft => 'Enviar a revisión';

  @override
  String get staffUseCamera => 'Usar cámara';

  @override
  String get staffCameraUnavailable =>
      'Cámara no disponible. Introduce el código manualmente.';

  @override
  String get staffManualEntry => 'Introducir manualmente';

  @override
  String get staffChooseScan =>
      'Escanea la etiqueta o introduce su código manualmente.';

  @override
  String get staffStartUpi => 'Solicitar pago UPI';

  @override
  String get staffVerifyUpi => 'Verificar pago UPI';

  @override
  String get staffLinkQueued => 'Enlace de pago en cola';

  @override
  String get staffCatalogueSearch => 'Buscar productos cargados';

  @override
  String get staffMore => 'Cargar más';

  @override
  String get staffDeliveryFee => 'Gastos de entrega';

  @override
  String get staffTax => 'Impuestos';

  @override
  String get staffPayable => 'Total a pagar';

  @override
  String get staffQuoteExpires => 'Vencimiento de la cotización';

  @override
  String get staffUploadLabel => 'Cargar foto de la etiqueta';

  @override
  String get staffExtract => 'Solicitar sugerencias de OCR';

  @override
  String get staffEvidenceTooLarge => 'Elige un JPEG o PNG de hasta 8 MB.';
}
