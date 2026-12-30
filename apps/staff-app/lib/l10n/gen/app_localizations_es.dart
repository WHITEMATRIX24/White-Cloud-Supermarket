// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get gs1Missing => 'Sin datos disponibles. Consulte la etiqueta.';

  @override
  String get gs1Front => 'Frente';

  @override
  String get gs1Back => 'Reverso';

  @override
  String get gs1NoPhoto => 'Sin foto disponible';

  @override
  String get gs1PhotoFailed =>
      'No se pudo cargar la foto. Pulsa actualizar para reintentar.';

  @override
  String get gs1PhotoDuplicate => 'La misma imagen que el frente';

  @override
  String get gs1Use => 'Revisar en borrador';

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
      'No se pudo iniciar sesión. Comprueba tus credenciales o el código.';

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
  String get staffRequestDraftReview => 'Preparar el envío';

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
  String get staffAssistedMonitoring => 'Sesiones recientes';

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
  String get staffCancelCall => 'Cancelar sesión';

  @override
  String get staffCancelCallMessage =>
      '¿Finalizar esta llamada y descartar el carrito pendiente? Los pedidos realizados no se modificarán.';

  @override
  String get staffKeepCall => 'Mantener sesión';

  @override
  String get staffCallEnded => 'Sesión cancelada';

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
  String get staffUnpick => 'Devolver al inventario';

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
  String get staffSupplier => 'Proveedor';

  @override
  String get staffVersion => 'Referencia de versión aprobada';

  @override
  String get staffBatch => 'Número de lote';

  @override
  String get staffPrintedMrp => 'Precio máximo impreso (₹)';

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
  String get staffSubmitDraft => 'Enviar al responsable';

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

  @override
  String get staffBadgeLabel => 'APP PERSONAL';

  @override
  String get staffAppTagline => 'App de personal';

  @override
  String get staffSignInHeadline => 'Acceso';

  @override
  String get staffSignInHighlight => 'del personal';

  @override
  String get staffSignInBody => 'Usa tus credenciales de personal asignadas.';

  @override
  String get staffCredentialLabel => 'ID de personal o correo laboral';

  @override
  String get staffPasswordShow => 'Mostrar';

  @override
  String get staffPasswordHide => 'Ocultar';

  @override
  String get staffSignInSecurely => 'Iniciar sesión segura';

  @override
  String get staffRoleAccessNote => 'El acceso sigue tu rol y tienda asignada.';

  @override
  String get staffNeedHelpSignIn => '¿Necesitas ayuda para entrar?';

  @override
  String get staffHelpSignInBody =>
      'Contacta con el responsable de tu tienda o administrador para restablecer tu contraseña o autenticador.';

  @override
  String get staffVerificationTitle => 'Verificación';

  @override
  String get staffAuthStepSubtitle =>
      'Tu rol requiere un segundo paso. Introduce el código de seis dígitos de tu aplicación autenticadora.';

  @override
  String get staffCodesRefreshHint =>
      'Los códigos se actualizan cada 30 segundos.';

  @override
  String get staffVerifyContinue => 'Verificar y continuar';

  @override
  String get staffBackToSignIn => 'Volver al inicio';

  @override
  String get staffWorkspaceHeading => '¿Dónde trabajas hoy?';

  @override
  String get staffWorkspaceSubheading =>
      'Solo se muestran las asignaciones autorizadas para ti.';

  @override
  String get staffContinueWorkspace => 'Continuar al espacio';

  @override
  String get staffOnline => 'En línea';

  @override
  String get staffOffline => 'Sin conexión';

  @override
  String get staffSessionExpiredTitle => 'Sesión expirada';

  @override
  String get staffSessionExpiredBody =>
      'Por tu seguridad, vuelve a iniciar sesión. El trabajo sin enviar sigue protegido en este dispositivo.';

  @override
  String get staffSignInAgain => 'Iniciar sesión de nuevo';

  @override
  String get staffNavHome => 'Inicio';

  @override
  String get staffNavScan => 'Escanear';

  @override
  String get staffNavActivity => 'Actividad';

  @override
  String get staffNavTasks => 'Tareas';

  @override
  String get staffNavDeliveries => 'Entregas';

  @override
  String get staffNavCash => 'Efectivo';

  @override
  String get staffNavSessions => 'Sesiones';

  @override
  String get staffNavExceptions => 'Excepciones';

  @override
  String get staffNavReviews => 'Revisiones';

  @override
  String get staffNavAccount => 'Cuenta';

  @override
  String get staffProductIntake => 'ALTA DE PRODUCTOS';

  @override
  String get staffScanToReceive => 'Escanea para recibir';

  @override
  String get staffReceiverHeroBody =>
      'Identifica un producto o inicia un borrador.';

  @override
  String get staffOpenScanner => 'Abrir escáner';

  @override
  String get staffPendingSync => 'Sincronización pendiente';

  @override
  String get staffYourOperations => 'Tus operaciones';

  @override
  String get staffReceiveStock => 'Recibir stock';

  @override
  String get staffApprovedVersions => 'Versiones aprobadas';

  @override
  String get staffCountByBin => 'Contar por ubicación';

  @override
  String staffItemsAwaitingSync(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementos pendientes de sincronizar',
      one: '1 elemento pendiente de sincronizar',
    );
    return '$_temp0';
  }

  @override
  String get staffReviewQueueHint =>
      'Revisa la cola protegida antes de cambiar de tienda.';

  @override
  String get staffIdentifyProduct => 'Identificar producto';

  @override
  String get staffIdentifySubtitle =>
      'Escanea un producto o introduce su código.';

  @override
  String get staffScanProductBarcode => 'Escanear código de producto';

  @override
  String get staffCenterCodeHint => 'Centra el código dentro del marco';

  @override
  String get staffManualBarcode => 'Código manual';

  @override
  String get staffCameraFallbackTitle => '¿Cámara no disponible?';

  @override
  String get staffCameraFallbackBody =>
      'Puedes introducir el código de barras manualmente.';

  @override
  String get staffLookupResultTitle => 'Resultado de búsqueda';

  @override
  String get staffBarcodeMatch => 'Coincidencia de código';

  @override
  String get staffConfirmProductMatch =>
      'Confirma que este es el producto que tienes delante.';

  @override
  String get staffUseApprovedVersion => 'Usar versión aprobada';

  @override
  String get staffNewProductDraft => 'Nuevo borrador de producto';

  @override
  String get staffOfflineQueue => 'Cola sin conexión';

  @override
  String get staffWaitingToSync => 'Esperando sincronización';

  @override
  String get staffSavedSecurelyHint =>
      'Tu trabajo está guardado de forma segura en este dispositivo.';

  @override
  String get staffProtectedQueueTitle => 'Cola protegida';

  @override
  String get staffTrySyncNow => 'Intentar sincronizar ahora';

  @override
  String get staffRecordObservation => 'Registrar observación';

  @override
  String get staffCountBinSubtitle =>
      'Cuenta lo que hay físicamente en la ubicación.';

  @override
  String get staffUnitsCounted => 'Unidades contadas';

  @override
  String get staffObservationNote => 'Nota de observación';

  @override
  String get staffObservationOnlyTitle => 'Solo observación';

  @override
  String get staffObservationOnlyBody =>
      'Cualquier ajuste requiere una revisión independiente.';

  @override
  String get staffSubmitObservation => 'Enviar observación';

  @override
  String get staffFulfilment => 'PREPARACIÓN';

  @override
  String get staffReadyToPick => 'Listo para recoger';

  @override
  String get staffPickerHeroBody =>
      'Reclama un pedido confirmado de la cola de tu tienda.';

  @override
  String get staffViewTasks => 'Ver tareas';

  @override
  String get staffAvailableTasks => 'Tareas disponibles';

  @override
  String get staffActiveTask => 'Tarea activa';

  @override
  String get staffContinueWorking => 'Seguir trabajando';

  @override
  String get staffPackBags => 'Empaquetar bolsas';

  @override
  String get staffCurrentOrder => 'Pedido actual';

  @override
  String get staffExceptionsTitle => 'Excepciones';

  @override
  String get staffShortageSafety => 'Faltante, seguridad';

  @override
  String get staffFilterAvailable => 'Disponibles';

  @override
  String get staffFilterMyTasks => 'Mis tareas';

  @override
  String get staffFilterPacked => 'Empaquetados';

  @override
  String get staffGoToBin => 'IR A UBICACIÓN';

  @override
  String get staffDeliveryWorkspace => 'ESPACIO DE REPARTO';

  @override
  String get staffNextDelivery => 'Tu próxima entrega';

  @override
  String get staffRiderHeroBody =>
      'Acepta entregas asignadas y registra el comprobante.';

  @override
  String get staffViewDeliveries => 'Ver entregas';

  @override
  String get staffAssignedCount => 'Asignadas';

  @override
  String get staffInProgressCount => 'En curso';

  @override
  String get staffTodaysCollection => 'Cobro de hoy';

  @override
  String get staffPhysicalCashLabel => 'EFECTIVO FÍSICO';

  @override
  String get staffViewSettlement => 'Ver liquidación';

  @override
  String get staffActiveAssignment => 'Asignación activa';

  @override
  String get staffPhoneAssistedEyebrow => 'PEDIDOS POR TELÉFONO';

  @override
  String get staffTakeCallOrder => 'Atender un pedido';

  @override
  String get staffStartNewSession => 'Iniciar nueva sesión';

  @override
  String get staffOrdersToday => 'Pedidos hoy';

  @override
  String get staffConsentFirst => 'Consentimiento primero';

  @override
  String get staffConsentFirstBody =>
      'Registra el consentimiento del cliente antes de hacer el pedido.';

  @override
  String get staffExactNumbersOnly => 'Solo números exactos';

  @override
  String get staffExactNumbersBody =>
      'La búsqueda por nombre o número parcial no está disponible.';

  @override
  String get staffReadItBack => 'Leer en voz alta';

  @override
  String get staffStoreOpsEyebrow => 'OPERACIONES DE TIENDA';

  @override
  String get staffKeepOpsMoving => 'Mantén las operaciones al día';

  @override
  String get staffViewExceptions => 'Ver excepciones';

  @override
  String get staffPickExceptions => 'Excepciones de recogida';

  @override
  String get staffDeliveryFailures => 'Fallos de entrega';

  @override
  String get staffNeedsDecision => 'Requiere decisión';

  @override
  String get staffIndependentDecisions => 'Decisiones independientes';

  @override
  String get staffIndependentDecisionsBody =>
      'No puedes revisar una solicitud enviada por ti.';

  @override
  String get staffSafetyHoldTitle => 'Retención de seguridad';

  @override
  String get staffDispatchBlockedTitle => 'Despacho bloqueado';

  @override
  String get staffDispatchBlockedBody =>
      'Las unidades afectadas deben ser devueltas físicamente.';

  @override
  String get staffNoRepeatDeductionTitle => 'Sin deducción repetida';

  @override
  String get staffNoRepeatDeductionBody =>
      'Un reintento no vuelve a descontar el mismo stock.';

  @override
  String get staffPickTaskTitle => 'Recogida';

  @override
  String get staffDeliveryTaskTitle => 'Entrega';

  @override
  String get staffResumePicking => 'Reanudar recogida';

  @override
  String get staffDeliveryCashConfirmNote =>
      'Después de registrar el efectivo, verifica el código de entrega del cliente.';

  @override
  String get staffConsentedLabel => 'Consentido';

  @override
  String get staffDecisionRequestsSubtitle => 'Solicitudes de ajuste';

  @override
  String get staffConnectionErrorTitle => 'Conexión no disponible';

  @override
  String get staffChangedLabel => 'Cambió la etiqueta del producto';

  @override
  String get staffChooseReceiptOption => 'Toca para seleccionar';

  @override
  String staffLabelPhoto(int number) {
    return 'Foto de la etiqueta $number';
  }

  @override
  String get staffNoSupplierMatch =>
      'No se encontró un proveedor. Comprueba el nombre o consulta a quien registra proveedores.';

  @override
  String get staffPickAccepted => 'Recogida registrada';

  @override
  String get staffNextPick => 'Próximo artículo por recoger';

  @override
  String get staffReadyForRider =>
      'Empacado y listo para asignar a un repartidor';

  @override
  String staffBagsLeft(int count) {
    return 'Bolsas pendientes de escanear: $count';
  }

  @override
  String get staffWaitingForReattempt =>
      'Esperando que el responsable revise esta entrega';

  @override
  String get staffReturnToReceiving => 'Devuelve las bolsas a Recepción';

  @override
  String get staffDeliveryVerified => 'Entrega verificada';

  @override
  String get staffOpenDelivery => 'Abrir entrega';

  @override
  String get staffAdminWeb => 'Gestión de la plataforma en Admin Web';

  @override
  String get staffAdminHandoff =>
      'Usa Admin Web para gestionar tiendas, acceso del personal y políticas.';

  @override
  String get staffUpiPending =>
      'El pago sigue pendiente. Vuelve a verificarlo cuando el cliente pague.';

  @override
  String get staffRefreshExpiredQuote =>
      'La cotización caducó. Solicita una nueva y léela al cliente.';

  @override
  String get staffScanPackage => 'Escanear envase';

  @override
  String get staffPackagePhotoHelp =>
      'Añade fotos claras del envase y de la etiqueta impresa. Usa el servicio de extracción disponible o introduce los datos manualmente.';

  @override
  String get staffCheckProduct => 'Comprobar datos del producto';

  @override
  String get staffEnterStock => 'Ingresar cantidad recibida';

  @override
  String get staffSendToManager => 'Enviar al responsable';

  @override
  String get staffLabelRead =>
      'Etiqueta escaneada. Comprueba los datos sugeridos.';

  @override
  String get staffLabelReadUnavailable =>
      'La app no pudo leer esta etiqueta. Ingresa los datos manualmente.';

  @override
  String get staffNeedsValue => 'Pendiente';

  @override
  String get staffMoreProductDetails => 'Más datos del producto';

  @override
  String get staffResolveProductConflicts =>
      'Algunos datos de la etiqueta difieren. Compruébalos en el envase.';

  @override
  String get staffStockReviewHelp =>
      'Comprueba los datos del envase, ingresa la cantidad y envía todo al responsable.';

  @override
  String get staffCheckedAgainstPackage =>
      'El receptor comprobó los datos del envase antes de ingresar la cantidad.';

  @override
  String get staffNeedPackagePhoto =>
      'Primero escanea o carga una foto clara de la etiqueta.';

  @override
  String get staffNeedProductBasics =>
      'Abre Comprobar datos del producto e indica el nombre y si es alimento envasado.';

  @override
  String get staffDraftStockInvalid =>
      'Comprueba el proveedor, la ubicación y la referencia de compra antes de enviar.';

  @override
  String get staffFieldPhotoMismatch =>
      'Usa una foto clara de la etiqueta o del reverso para confirmar los datos.';

  @override
  String get staffDraftValuesInvalid =>
      'Comprueba los datos del producto. El tamaño requiere una cantidad y una unidad.';

  @override
  String get staffPurchaseDoesNotMatch =>
      'Comprueba que la referencia de compra coincida con el proveedor y el producto.';

  @override
  String get receiverNavReceive => 'Recibir';

  @override
  String get receiverReceiveProducts => 'Recibir productos';

  @override
  String get receiverReceiveHint =>
      'Escanea los productos entrantes y registra cada lote.';

  @override
  String get receiverStartDelivery => 'Iniciar recepción';

  @override
  String get receiverContinueDelivery => 'Continuar recepción';

  @override
  String get receiverFinishDelivery => 'Finalizar recepción';

  @override
  String get receiverReceiptsRecorded => 'Recepciones aceptadas';

  @override
  String get receiverSavedWorkRemains =>
      'Los registros guardados siguen disponibles en Actividad.';

  @override
  String get receiverAddPhoto => 'Añadir foto';

  @override
  String get receiverCameraLabel =>
      'Cámara — foto de etiqueta (guardada de forma segura)';

  @override
  String get receiverGalleryOnline => 'Galería — subir en línea';

  @override
  String get receiverSubmissionWarning =>
      'Confirma los datos impresos y la evidencia antes de enviar. El envío no supone aprobación ni autorización de venta.';

  @override
  String get receiverInventory => 'Inventario';

  @override
  String get receiverInventoryHint => 'Ver lotes y cantidades';

  @override
  String get receiverMySubmissions => 'Productos enviados';

  @override
  String get receiverSubmissionsHint => 'Continuar o consultar la revisión';

  @override
  String get receiverSync => 'Sincronización';

  @override
  String get receiverReceiptSuccess => 'Mercancía recibida';

  @override
  String get receiverBarcodeOptions => 'Tipo de código / opciones manuales';

  @override
  String get receiverManufacturerCode => 'Código del fabricante (GTIN)';

  @override
  String get receiverStoreCode => 'Código de la tienda';

  @override
  String get receiverFindProduct => 'Buscar producto manualmente';

  @override
  String get receiverMatchAndReceive => 'Producto correcto — recibir';

  @override
  String get receiverRegisterProduct => 'Registrar producto';

  @override
  String get receiverVerifyDetails => 'Verificar datos impresos';

  @override
  String get receiverVerifyHint =>
      'Selecciona cada dato observado y confírmalo con el envase real.';

  @override
  String get receiverSubmitted => 'Enviado para aprobación';

  @override
  String get receiverSubmittedHint =>
      'El registro se ha enviado. La mercancía recibida permanece retenida hasta su verificación y liberación independiente.';

  @override
  String get receiverReceiveOnHold => 'Recibir mercancía retenida';

  @override
  String get receiverScanNext => 'Escanear siguiente producto';

  @override
  String get receiverNoPendingUploads => 'No hay cargas pendientes';

  @override
  String get receiverRecentUploads => 'Cargas aceptadas';

  @override
  String get receiverNeedsAttention => 'Requiere atención';

  @override
  String get receiverUnfinished => 'Sin terminar';

  @override
  String get receiverNeedsChanges => 'Requiere cambios';

  @override
  String get receiverReadyToSubmit => 'Listo para enviar';

  @override
  String get receiverApproved => 'Aprobado';

  @override
  String get receiverRejected => 'Rechazado';

  @override
  String get receiverClosedDraft => 'Registro cerrado';

  @override
  String get receiverInventoryLimited =>
      'Hasta 200 lotes coincidentes. Refine la búsqueda para encontrar un producto o ubicación.';

  @override
  String get receiverAvailable => 'Disponible';

  @override
  String get receiverOnHold => 'Retenido';

  @override
  String get receiverExpiry => 'Caducidad';

  @override
  String get receiverSynced => 'Sincronizado';

  @override
  String get receiverConfirmBeforeReview =>
      'Confirma el nombre del producto y si es un alimento envasado, y resuelve cualquier discrepancia antes de continuar.';

  @override
  String get receiverMrpRupees => 'Precio máximo impreso por envase (₹)';

  @override
  String get receiverSelectBatch => 'Buscar producto o lote';

  @override
  String get receiverAdvanced => 'Opciones avanzadas';

  @override
  String get receiverUnknownLocation => 'Ubicación no disponible';

  @override
  String get receiverDamageHint =>
      'Elija el lote y la ubicación, indique la cantidad y adjunte una foto.';

  @override
  String get receiverRetryDamage => 'Reintentar el mismo informe';

  @override
  String get receiverRetryDamageHint =>
      'El informe se guarda de forma segura antes de enviarlo. Reintente el mismo informe; no cree duplicados.';

  @override
  String get receiverDamageRecorded => 'Daño registrado';

  @override
  String get receiverDamageRecordedHint =>
      'El servidor aceptó el informe. Siga las instrucciones de seguridad y revisión.';

  @override
  String get receiverStartCount => 'Iniciar recuento';

  @override
  String get receiverResumeCount => 'Ver o continuar el último recuento';

  @override
  String get receiverPhysical => 'Físico';

  @override
  String get receiverSellable => 'Vendible';

  @override
  String get receiverReserved => 'Reservado';

  @override
  String get receiverPicked => 'Recogido';

  @override
  String get receiverOriginalBin => 'Ubicación original';

  @override
  String get receiverViewBins => 'Ver ubicaciones actuales';

  @override
  String get receiverSearchInventory => 'Buscar producto, lote o ubicación';

  @override
  String get receiverAllBatches => 'Todos';

  @override
  String get receiverHeldBatches => 'Retenidos';

  @override
  String get receiverExpiryBatches => 'Con caducidad';

  @override
  String get receiverBack => 'Atrás';

  @override
  String get receiverContinue => 'Continuar';

  @override
  String get receiverStepPhotos => 'Fotos';

  @override
  String get receiverStepDetails => 'Detalles';

  @override
  String get receiverStepVerify => 'Verificar';

  @override
  String get receiverStepSubmit => 'Enviar';

  @override
  String get receiverSessionRestored => 'Continuar la recepción guardada';

  @override
  String get receiverCountQuantityRequired =>
      'Introduzca la cantidad física contada antes de enviar.';

  @override
  String get receiverCountNeedsReview =>
      'Este recuento necesita revisión. Revise el último antes de iniciar otro.';

  @override
  String get receiverBatchStatus => 'Estado del lote';

  @override
  String get receiverHeld => 'Retención de seguridad';

  @override
  String get receiverLive => 'Lote liberado';

  @override
  String get receiverExpired => 'Caducado';

  @override
  String get receiverPending => 'Pendiente de verificación';

  @override
  String get receiverRejectedLot => 'Rechazado';

  @override
  String get receiverNewPhoto => 'Tomar una foto';

  @override
  String get receiverSyncCaution =>
      'Solo los borradores y las pruebas se reintentan automáticamente. Las recepciones y daños requieren confirmación.';

  @override
  String get receiverGalleryPhoto => 'Elegir una foto';

  @override
  String get receiverReturnConfirm => 'Confirmar devolución física';

  @override
  String get receiverReviewedCount => 'Revisado';

  @override
  String get receiverDiscardRejected => 'Borrar informe rechazado';

  @override
  String get receiverDiscardRejectedHint =>
      'Borre el informe solo después de comprobar el rechazo. No cambia el inventario del servidor.';

  @override
  String get receiver3Review => 'Revisar información del producto';

  @override
  String get receiver3ReviewHint =>
      'Compruebe cada valor con la foto del envase. Corrija los errores antes de confirmar.';

  @override
  String get receiver3Food => 'Alimento envasado';

  @override
  String get receiver3NonFood => 'Producto no alimentario';

  @override
  String get receiver3Classify => 'Elija el tipo de producto';

  @override
  String get receiver3FoodHint => 'Ingredientes, nutrición y alérgenos';

  @override
  String get receiver3NonFoodHint => 'Cuidado personal, limpieza y hogar';

  @override
  String get receiver3SelectReviewed =>
      'Seleccionar todos los valores revisables';

  @override
  String get receiver3Attest =>
      'He comprobado los valores seleccionados con las fotos indicadas del envase.';

  @override
  String get receiver3ConfirmSelected => 'Confirmar campos seleccionados';

  @override
  String get receiver3Conflict => 'Valores en conflicto: elija el correcto';

  @override
  String get receiver3PickEvidence => 'Elija la foto que demuestra este valor';

  @override
  String get receiver3EvidenceMissing =>
      'Añada la foto adecuada del envase o lote antes de confirmar.';

  @override
  String get receiver3Verified => 'Verificado';

  @override
  String get receiver3Unverified => 'Requiere verificación';

  @override
  String get receiver3AuditReason => 'Verificado con el envase del producto';

  @override
  String get receiver3ReviewReason =>
      'El receptor revisó y confirmó la etiqueta del producto.';

  @override
  String get receiver3ReviewRequired =>
      'Revise estos campos antes de continuar:';

  @override
  String get receiver3Photos => 'Fotos del envase';

  @override
  String get receiver3Front => 'Parte frontal del envase';

  @override
  String get receiver3Back => 'Parte posterior / etiqueta';

  @override
  String get receiver3LotPhoto => 'Lote, fechas y PVP impreso';

  @override
  String get receiver3OtherPhoto => 'Otra foto de etiqueta';

  @override
  String get receiver3PhotoAttached => 'Adjunta: aún sin extraer';

  @override
  String get receiver3PhotoSuccess => 'Extracción completada';

  @override
  String get receiver3PhotoEmpty =>
      'No hay campos legibles: use una foto más clara o introduzca los datos.';

  @override
  String get receiver3PhotoTimeout =>
      'Tiempo de extracción agotado: reintentar';

  @override
  String get receiver3PhotoDisabled => 'Servicio OCR no configurado';

  @override
  String get receiver3PhotoFailed =>
      'Extracción fallida: reintente o revise los registros';

  @override
  String get receiver3ExtractAll => 'Leer fotos pendientes o fallidas';

  @override
  String get receiver3Processing => 'Leyendo etiqueta…';

  @override
  String get receiver3PhotoRetention =>
      'La evidencia adjunta se conserva para auditoría. Añada una foto más clara para corregirla.';

  @override
  String get receiver3Required => 'Obligatorio';

  @override
  String get receiver3Optional => 'Detalles adicionales';

  @override
  String get receiver3SupplierNeeded => '¿No aparece el proveedor?';

  @override
  String get receiver3SupplierHandoff =>
      'Preparar solicitud de registro del proveedor';

  @override
  String get receiver3SupplierNote =>
      'Un gerente debe registrar y aprobar a los nuevos proveedores antes de recibir stock. Esto prepara una solicitud para compartir con su gerente; no crea un registro.';

  @override
  String get receiver3SupplierName => 'Nombre de la empresa proveedora';

  @override
  String get receiver3SupplierPhone => 'Número de contacto';

  @override
  String get receiver3SupplierGst => 'GSTIN (si corresponde)';

  @override
  String get receiver3SupplierAddress => 'Dirección comercial';

  @override
  String get receiver3SupplierCopy => 'Copiar solicitud para el gerente';

  @override
  String get receiver3SupplierCopied =>
      'Solicitud copiada. Envíela a su gerente con la factura de respaldo.';

  @override
  String get receiver3Quantity => 'Unidades recibidas';

  @override
  String get receiver3DamagePackaging => 'Envase dañado';

  @override
  String get receiver3DamageLeak => 'Fuga';

  @override
  String get receiver3DamageExpired => 'Caducado';

  @override
  String get receiver3DamageBroken => 'Producto roto';

  @override
  String get receiver3DamageSeal => 'Sello roto';

  @override
  String get receiver3Other => 'Otro';

  @override
  String get receiver3PrintedDate =>
      'Fecha impresa (tal como figura en el envase)';

  @override
  String get receiver3Category => 'Categoría';

  @override
  String get receiver3Tax => 'Clasificación fiscal';

  @override
  String get receiver3Change => 'Cambiar';

  @override
  String get receiver3PickSupplier => 'Elegir proveedor';

  @override
  String get receiver3Set => 'Asignado: toque para ver o cambiar';

  @override
  String get receiver3Source => 'Fuente';

  @override
  String get receiver3NoValue => 'No capturado';

  @override
  String get receiver3ContinueReview => 'Continuar al envío';

  @override
  String get receiver3Submit => 'Enviar para aprobación del gerente';

  @override
  String get receiver3FinishReview =>
      'Confirme los campos obligatorios y resuelva los conflictos primero.';

  @override
  String get receiver3Correction => 'Corregir valor';

  @override
  String get receiver3CorrectionReason =>
      'Motivo de la corrección o resolución del conflicto';

  @override
  String get receiver3Manual => 'Introducir o editar valores faltantes';

  @override
  String get receiver3EvidenceType => 'Tipo de foto';

  @override
  String get receiver3SelectBin => 'Seleccione una ubicación';

  @override
  String get receiver3DamageReason => 'Seleccione el motivo del daño';

  @override
  String get receiver3FoodOnly => 'Declaraciones alimentarias';

  @override
  String get receiver3NotApplicable => 'No aplicable';

  @override
  String get receiver3MissingEvidence => 'Sin evidencia adecuada';

  @override
  String get receiver3ImageSource => 'Elija cámara o galería';

  @override
  String get receiver3PendingUpload =>
      'Foto en cola para carga segura. Reintente desde Sincronización si está sin conexión.';

  @override
  String get receiver3ChooseUnit => 'Elija la unidad de cantidad';

  @override
  String get receiver3ManualConflict =>
      'Una corrección crea una nueva observación. Selecciónela en conflictos y registre el motivo.';

  @override
  String get receiver3ViewPhoto => 'Ver foto de evidencia';

  @override
  String get receiver3PackMrp => 'PVP impreso en el lote (₹)';

  @override
  String get receiverDeleteEntry => 'Eliminar registro';

  @override
  String receiverDeleteEntryConfirm(String product) {
    return '¿Quitar $product de tus envíos activos? Se conservarán el historial y las fotos. No se pueden eliminar registros con existencias recibidas o decisiones del gerente.';
  }

  @override
  String get receiverEntryDeleted => 'Registro eliminado.';

  @override
  String get receiverDeleteSyncFirst =>
      'Sincroniza las fotos pendientes antes de eliminar un registro.';

  @override
  String get receiverDeleteManagerDecision =>
      'Este producto ya tiene una decisión del gerente o una publicación. Pide al gerente que gestione los cambios.';

  @override
  String get receiverDeleteStockReceived =>
      'Ya se recibieron existencias de este producto. Pide al gerente que lo resuelva en inventario.';

  @override
  String get staffDeleteBag => 'Eliminar bolsa';

  @override
  String get staffDeleteBagConfirm =>
      '¿Eliminar esta bolsa sin sellar? Retira sus productos. Seguirán recogidos y podrás colocarlos en otra bolsa. No se puede reutilizar la etiqueta.';

  @override
  String get staffKeepBag => 'Conservar bolsa';

  @override
  String get staffOrderProgress => 'Progreso del pedido';

  @override
  String get staffAwaitManager => 'Pendiente de revisión del gerente';

  @override
  String get staffSealAllBags =>
      'Sella todas las bolsas activas antes de terminar.';

  @override
  String get staffBagContentsIncomplete =>
      'Empaca todos los productos recogidos antes de terminar.';

  @override
  String get staffDeliveryDelayTitle => 'Horario de entrega no disponible';

  @override
  String get staffDeliveryDelayBody =>
      'Espera la resolución del gerente y actualiza después.';

  @override
  String get staffReturnCancellation => 'Cancelación solicitada';

  @override
  String get staffReturnCancellationBody =>
      'Devuelve los productos antes de que el gerente finalice la cancelación.';

  @override
  String get staffReturnAwaitManager =>
      'Pendiente de revisión del gerente. Actualiza para ver el estado.';

  @override
  String get staffReturnReasonSafety => 'Devolución por seguridad';

  @override
  String get staffReturnReasonCancel => 'Cancelación del pedido';

  @override
  String get staffReturnQuantity => 'Cantidad a devolver';

  @override
  String get staffReturnShelf => 'Ubicación original del inventario';

  @override
  String get staffReturnBatch => 'Lote';

  @override
  String get staffReturnVerifyBag => '1. Verifica las etiquetas';

  @override
  String get staffReturnNoBag =>
      'No se requiere etiqueta para esta devolución.';

  @override
  String get staffReturnScanBag => 'Escanear etiqueta';

  @override
  String get staffReturnWrongBag =>
      'Esta etiqueta no corresponde a las bolsas requeridas.';

  @override
  String get staffReturnAllBags => 'Todas las etiquetas verificadas';

  @override
  String get staffReturnInspect => '2. Inspecciona el producto';

  @override
  String get staffReturnIntact => 'Intacto y sin daños';

  @override
  String get staffReturnDamaged => 'Dañado o inseguro';

  @override
  String get staffReturnIntactNote =>
      'Devuelve al estante indicado solo si es apto. El servidor verifica de nuevo.';

  @override
  String get staffReturnDamagedNote =>
      'Separa los productos dañados o inseguros del inventario vendible en la ubicación indicada. Se registran como bloqueados.';

  @override
  String get staffReturnPhysical => '3. Confirma la devolución física';

  @override
  String get staffReturnPhysicalCheck =>
      'He verificado el producto, lote y cantidad y he devuelto físicamente los artículos según las instrucciones.';

  @override
  String get staffReturnSubmit => 'Confirmar devolución';

  @override
  String get staffReturnBagMismatch =>
      'Falló la verificación de la bolsa. Actualiza y escanea las etiquetas requeridas.';

  @override
  String get staffReturnStockMismatch =>
      'Los datos de inventario cambiaron. Actualiza antes de continuar.';

  @override
  String get receiverVerifyTitle => 'Comprobar datos del producto';

  @override
  String get receiverVerifyIntro =>
      'Revise primero los datos obligatorios y compare los valores con el envase.';

  @override
  String get receiverVerifyProgress => 'Progreso de verificación';

  @override
  String get receiverVerifyRequiredRemaining =>
      'campos obligatorios por resolver';

  @override
  String get receiverVerifyOptionalRemaining =>
      'campos adicionales por revisar';

  @override
  String get receiverVerifyPriority =>
      'Empiece por las comprobaciones obligatorias';

  @override
  String get receiverVerifyPriorityHint =>
      'Resuelva los conflictos y los datos obligatorios que faltan. Revise los datos adicionales antes de enviar.';

  @override
  String get receiverVerifyRequired => 'Comprobación obligatoria';

  @override
  String get receiverVerifyAdditional => 'Comprobación adicional';

  @override
  String get receiverVerifyChooseField => 'Elegir un campo';

  @override
  String get receiverVerifyChooseValue =>
      'Elija el valor impreso en el envase.';

  @override
  String get receiverVerifyCompareHint => 'Compare este valor con la foto.';

  @override
  String get receiverVerifyEnteredValue => 'Valor registrado';

  @override
  String get receiverVerifyEditValue => 'Editar valor';

  @override
  String get receiverVerifyProof => 'Evidencia del envase';

  @override
  String get receiverVerifyConfirmHint =>
      'Confirme solo después de comprobar el valor con la foto.';

  @override
  String get receiverVerifyConfirmMatch => 'Coincide con el envase: confirmar';

  @override
  String get receiverVerifyConflictReason =>
      'El receptor seleccionó el valor correcto tras comparar las observaciones con la evidencia del envase.';

  @override
  String get receiverVerifyBatchTitle => 'Revisar otros valores de esta foto';

  @override
  String get receiverVerifyBatchHint =>
      'Compruebe todos los valores de la lista con esta foto. Corrija los errores antes de confirmar el grupo.';

  @override
  String get receiverVerifyConfirmBatch =>
      'Confirmar todos los valores de la lista';

  @override
  String get receiverVerifyFields => 'campos';

  @override
  String get receiverVerifyNextField => 'Siguiente campo';

  @override
  String get receiverVerifyCompleted => 'Campos verificados';

  @override
  String get receiverVerifyReady => 'Comprobaciones obligatorias completas';

  @override
  String get receiverVerifyReadyHint =>
      'Puede continuar al envío. Aún se requiere aprobación del gerente.';

  @override
  String get receiverVerifyMissingHint =>
      'Introduzca el valor impreso en el producto y compruébelo con la evidencia.';

  @override
  String get receiverVerifyPurchaseHint =>
      'Compruebe la referencia de compra y el proveedor de la recepción.';

  @override
  String get receiverVerifyClassificationHint =>
      'Seleccione una clasificación registrada válida mediante Editar valor.';

  @override
  String get receiverVerifyPhotoUnavailable =>
      'Foto no disponible. Reintente o abra la foto original.';

  @override
  String get receiverVerifyPhotoZoom => 'Abrir / ampliar foto';

  @override
  String get receiverVerifyPhotoRetry => 'Reintentar foto';

  @override
  String get receiverVerifyDeclarationHint =>
      'Elija lo que declara el envase. No adivine los datos que faltan.';

  @override
  String get receiverVerifyNutrient => 'Nutriente';

  @override
  String get receiverVerifyNutrientValue => 'Cantidad impresa';

  @override
  String get receiverVerifyRda => '% VRN (opcional)';

  @override
  String get receiverVerifyAddNutrient => 'Añadir nutriente';

  @override
  String get receiverVerifyRemoveNutrient => 'Eliminar nutriente';

  @override
  String get receiverVerifyListHint =>
      'Introduzca un elemento por línea. Puede pegar la lista impresa.';

  @override
  String get supplierNew => 'Registrar nuevo proveedor';

  @override
  String get supplierHint =>
      'Introduzca los datos y adjunte la factura real. El gerente revisará la solicitud.';

  @override
  String get supplierInvoice => 'Foto de factura obligatoria';

  @override
  String get supplierAttached => 'Foto seleccionada';

  @override
  String get supplierCamera => 'Cámara';

  @override
  String get supplierGallery => 'Galería';

  @override
  String get supplierPhotoError =>
      'Seleccione una imagen JPEG o PNG de hasta 8 MiB.';

  @override
  String get supplierSubmit => 'Enviar para aprobación';

  @override
  String get supplierSending => 'Enviando…';

  @override
  String get supplierSent => 'Solicitud enviada al gerente.';

  @override
  String get supplierHistory => 'Mis solicitudes de proveedor';

  @override
  String get supplierRequests => 'Solicitudes de proveedor';

  @override
  String get supplierPending => 'Pendiente';

  @override
  String get supplierApproved => 'Aprobado';

  @override
  String get supplierRejected => 'Rechazado';

  @override
  String get supplierReview => 'Revisar proveedor';

  @override
  String get supplierApprove => 'Aprobar proveedor';

  @override
  String get supplierReject => 'Rechazar proveedor';

  @override
  String get supplierReason => 'Motivo de revisión';

  @override
  String get supplierReviewHint =>
      'Compruebe los datos y la factura antes de aprobar.';

  @override
  String get supplierNoRequests => 'No hay solicitudes en esta categoría.';

  @override
  String get supplierRefresh => 'Actualizar solicitudes';

  @override
  String get supplierNext => 'Página siguiente';

  @override
  String get supplierBack => 'Página anterior';

  @override
  String get supplierInvoiceOpen => 'Ver factura';

  @override
  String get supplierInvoiceFailed => 'No se pudo cargar la factura.';

  @override
  String get supplierDecisionSaved => 'Decisión guardada.';

  @override
  String get supplierDuplicate =>
      'El proveedor ya existe o hay una solicitud pendiente.';

  @override
  String get staffPickPhysicalCheck =>
      'Compruebe el producto y el lote en la ubicación asignada. Confirme solo la cantidad que recogió. Si falta algo, está dañado o no coincide, informe una recogida incompleta.';

  @override
  String get staffPickConfirmQuantity => 'Confirmar cantidad recogida';

  @override
  String get receiverReturnsSection => 'Devoluciones';

  @override
  String get receiverFailedDeliveryReturns => 'Entregas fallidas';

  @override
  String get receiverFailedDeliveryReturnsHint =>
      'Recibir bolsas no entregadas';

  @override
  String get receiverCustomerProductReturns => 'Devoluciones de clientes';

  @override
  String get receiverCustomerProductReturnsHint =>
      'Recibir productos tras la entrega';

  @override
  String get receiverGridDamageHint => 'Informar de productos dañados';

  @override
  String get receiverGridSubmissionsHint => 'Continuar o revisar registros';

  @override
  String get receiverProductType => 'Tipo de producto';

  @override
  String get receiverStandardProduct => 'Producto normal';

  @override
  String get receiverManufacturerPack => 'Paquete del fabricante';

  @override
  String get receiverPackInstructions =>
      'Usa el código de barras y el precio máximo del paquete exterior sellado. Cuenta cada paquete como una unidad.';

  @override
  String get receiverPackHint =>
      'Elige Paquete del fabricante para un paquete sellado de varias unidades que se vende como un solo producto.';

  @override
  String get expiredStock => 'Stock caducado';

  @override
  String get expiredHint =>
      'Revisar lotes caducados y solicitar su eliminación';

  @override
  String get expiredEmpty => 'No hay stock caducado pendiente de solicitud.';

  @override
  String get expiredRequest => 'Solicitar eliminación';

  @override
  String get expiredSubmit => 'Enviar para aprobación';

  @override
  String get expiredSent =>
      'Solicitud enviada. Separa el stock hasta su aprobación.';

  @override
  String get expiredChanged =>
      'El stock o la solicitud ha cambiado. Actualiza la lista.';

  @override
  String get expiredPhoto => 'Fotografía el lote y la fecha de caducidad.';

  @override
  String get expiredBatch => 'Lote';

  @override
  String get expiredBin => 'Ubicación';

  @override
  String get expiredDate => 'Caducado';

  @override
  String get expiredCount => 'Confirma la cantidad física';

  @override
  String get expiredInvalid =>
      'Introduce una cantidad positiva que no supere el stock bloqueado.';

  @override
  String get expiredPhotoError =>
      'Usa una foto clara en JPEG o PNG e intenta de nuevo.';

  @override
  String get expiredRefresh => 'Actualizar stock caducado';

  @override
  String get packReview => 'Revisar paquete';

  @override
  String get packDismantle => 'Desmontar y recuperar';

  @override
  String get packWhole => 'Desechar todo el paquete';

  @override
  String get packHint =>
      'Selecciona los productos intactos para su inspección. Los demás se desecharán tras la aprobación. Separa lo recuperado hasta su verificación.';

  @override
  String get packWholeHint =>
      'Todo el contenido se desechará tras la aprobación.';

  @override
  String get packRecover => 'Separar para revisión';

  @override
  String get packDiscard => 'Desechar';

  @override
  String get packChoose =>
      'Selecciona un artículo o desecha el paquete entero.';
}
