import 'package:white_cloud_customer/l10n/gen/app_localizations.dart';

/// Translate presentation text only. Keep the source names in API requests,
/// cached records, receipts and order snapshots.
extension ShoppingLabels on AppLocalizations {
  String noticeLabel(String? event, {String? fallback}) => switch (event) {
    'DELIVERY_RESCHEDULED' => noticeDeliveryRescheduled,
    'ORDER_CONFIRMED' => noticeOrderConfirmed,
    'ORDER_DISPATCHED' => noticeDispatched,
    'DELIVERY_FAILED' => noticeDeliveryFailed,
    'ORDER_CANCELLED' => noticeCancelled,
    'PAYMENT_PAID' => noticePaid,
    'REFUND_INITIATED' => noticeRefundStarted,
    'REFUND_SETTLED' => noticeRefundSettled,
    'INVOICE_AVAILABLE' => redesignViewInvoice,
    'ORDER_DELIVERED' => trackingDelivered,
    'SUPPORT_OPENED' => '$supportChatTeam · $stateOpen',
    'SUPPORT_REPLY' => '$supportChatTeam · $supportMessage',
    'SUPPORT_REVIEW' => '$supportChatTeam · $stateUnderReview',
    'SUPPORT_REPLY_NEEDED' => '$supportChatTeam · $stateAwaitingYourReply',
    'SUPPORT_ESCALATED' => '$supportChatTeam · $stateEscalated',
    'SUPPORT_RESOLVED' => '$supportChatTeam · $stateResolved',
    'SUPPORT_CLOSED' => '$supportChatTeam · $stateClosed',
    'SUPPORT_REFUND_APPROVED' => '$stateRefund · $stateApproved',
    'SUPPORT_PAYOUT_RECORDED' => '$stateRefund · $statePaid',
    'SUPPORT_RETURN_APPROVED' => '$stateProductReturn · $stateApproved',
    'SUPPORT_RETURN_COLLECTED' => '$stateProductReturn · $stateCollected',
    'SUPPORT_RETURN_RECEIVED' => '$stateProductReturn · $stateReceived',
    'SUPPORT_RETURN_REVIEWED' => '$stateProductReturn · $stateReviewed',
    'SUPPORT_RETURN_CANCELLED' => '$stateProductReturn · $stateCancelled',
    'SUPPORT_CASE_UPDATED' => supportChatTeam,
    _ => fallback ?? notificationInbox,
  };

  String categoryLabel(String source) => switch (source) {
    'Dairy & Bakery' => categoryDairyBakery,
    'Staples & Pantry' => categoryStaplesPantry,
    'Spreads & Beverages' => categorySpreadsBeverages,
    'Fresh Produce' => categoryFreshProduce,
    'Snacks & Dry Fruits' => categorySnacksDryFruits,
    'Home & Kitchen' => categoryHomeKitchen,
    'Personal Care' => categoryPersonalCare,
    'Stationery & Office' => categoryStationeryOffice,
    'Adhesives' => categoryAdhesives,
    _ => source,
  };

  String statusLabel(String code) => switch (code) {
    'MISSING_PRODUCT' => stateMissingProduct,
    'INCORRECT_PRODUCT' => stateWrongProduct,
    'DAMAGED_GOODS' => stateDamagedGoods,
    'PAYMENT' => statePayment,
    'DELIVERY' => stateDelivery,
    'CANCELLATION' => stateCancellation,
    'REFUND' => stateRefund,
    'RETURN' => stateProductReturn,
    'OPEN' => stateOpen,
    'UNDER_REVIEW' => stateUnderReview,
    'WAITING_CUSTOMER' => stateAwaitingYourReply,
    'RESOLUTION_PROPOSED' => stateProposedSolution,
    'ESCALATED' => stateEscalated,
    'RESOLVED' => stateResolved,
    'CLOSED' => stateClosed,
    'APPROVED' => stateApproved,
    'COLLECTED' => stateCollected,
    'RECEIVED' => stateReceived,
    'REVIEWED' => stateReviewed,
    'CANCELLED' => stateCancelled,
    'PENDING' => statePending,
    'FAILED' => stateFailed,
    'PAID' => statePaid,
    'EXPIRED' => stateExpired,
    'VOIDED' => stateVoided,
    'REFUND_PENDING' => stateRefundPending,
    'PARTIALLY_REFUNDED' => statePartiallyRefunded,
    'REFUNDED' => stateRefunded,
    'REFUND_FAILED' => stateRefundFailed,
    'COLLECTION_DUE' => statePaymentDue,
    'COLLECTION_FAILED' => statePaymentCollectionFailed,
    'REQUESTED' => stateRequested,
    'PROCESSING' => stateProcessing,
    'SETTLED' => stateSettled,
    'REVIEW' => stateUnderReview,
    'CASH' => stateCash,
    'UPI' => 'UPI',
    _ =>
      code
          .toLowerCase()
          .split('_')
          .where((s) => s.isNotEmpty)
          .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
          .join(' '),
  };

  String unitLabel(String unit) {
    if (localeName == 'en') return unit;
    return switch (unit.toLowerCase()) {
      'kg' => displayKilogram,
      'g' => displayGram,
      'ml' => displayMillilitre,
      'l' => displayLitre,
      'pack' => displayPack,
      'pcs' => displayPieces,
      _ => unit,
    };
  }

  String factLabel(String value) {
    if (localeName == 'en') return value;
    if (value == 'TEST ONLY - unverified' ||
        value == 'TEST ONLY' ||
        value == 'Test Sample test') {
      return displayTestDataOnlyUnverified;
    }
    return switch (value) {
      'India' => displayIndia,
      'Local test' => displayLocalTest,
      _ => value,
    };
  }

  String photoLabel(String value) {
    if (localeName == 'en') return value;
    for (final side in ['front', 'back']) {
      final suffix = ' ($side)';
      if (value.endsWith(suffix)) {
        final name = value.substring(0, value.length - suffix.length);
        return '${productLabel(name)} (${side == 'front' ? displayFront : displayBack})';
      }
    }
    return productLabel(value);
  }

  /// Exact catalogue matches prevent substitutions in other brands or user text.
  String productLabel(String name) {
    if (localeName == 'en') return name;
    return switch (name) {
      'Aachi Tomato Pickle' => 'Aachi $itemTomatoPickle',
      'Aachi Vatha Kulambu Rice Paste' => 'Aachi $itemVathaKulambuRicePaste',
      'Amul Pro Chocolate 500 GM' =>
        'Amul Pro $itemChocolate 500 ${unitLabel('g')}',
      'Antiseptic Liquid' => 'Dettol $itemAntisepticLiquid',
      'Anveshan Wild Forest Honey' => 'Anveshan $itemWildForestHoney',
      'Auric Cow Ghee' => 'Auric $itemCowGhee',
      'Balaji Crunchem Masala Masti Wafers' =>
        'Balaji Crunchem $itemMasalaWafers',
      'Balaji Crunchem Simply Salted Wafers' =>
        'Balaji Crunchem $itemSaltedWafers',
      'Balaji Crunchex Simply Salted' => 'Balaji Crunchex $itemSaltedChips',
      'Balaji Katak Batak Chilli Lemon' =>
        'Balaji Katak Batak $itemChilliAndLemon',
      'Balaji Rumbles Pudina Twist' => 'Balaji Rumbles $itemMintChips',
      'Balaji Scoopitos Masala' => 'Balaji Scoopitos $itemMasalaSnack',
      'Beyond Snack Desi Masala Kerala Banana Chips' =>
        'Beyond Snack $itemKeralaBananaChipsWithSpices',
      'Bingo Tedhe Medhe Masala' => 'Bingo Tedhe Medhe $itemMasalaSnack',
      'Britannia Little Hearts Classic' =>
        'Britannia Little Hearts $itemClassicBiscuits',
      'Cadbury Dipped Oreo' => 'Cadbury Oreo $itemChocolateCoatedBiscuits',
      'Chandrika Sandal Soap' => 'Chandrika $itemSandalwoodSoap',
      'Cibaca Toothpaste' => 'Cibaca $itemToothpaste',
      'Closeup Toothpaste - 2 x 150 g' =>
        'Closeup $itemToothpaste 2 × 150 ${unitLabel('g')}',
      'Colgate Active Salt Toothpaste' => 'Colgate Active Salt $itemToothpaste',
      'Colgate Dental Cream Toothpaste' =>
        'Colgate Dental Cream $itemToothpaste',
      'Colgate Herbal Toothpaste' => 'Colgate $itemHerbalToothpaste',
      'Colgate Kids Batman Toothpaste' =>
        'Colgate Batman $itemToothpasteForChildren',
      'Colgate Kids Strawberry Toothpaste' =>
        'Colgate $itemStrawberryToothpasteForChildren',
      'Colgate Plax Freshmint Mouthwash' =>
        'Colgate Plax Freshmint $itemMouthwash',
      'Colgate Plax Gentle Care Mouthwash' =>
        'Colgate Plax Gentle Care $itemMouthwash',
      'Colgate Plax Peppermint Mouthwash' =>
        'Colgate Plax $itemPeppermintMouthwash',
      'Colgate Sensitive Toothpaste' => 'Colgate Sensitive $itemToothpaste',
      'Colgate Sensitive Toothpaste - 2 x 80 g' =>
        'Colgate Sensitive $itemToothpaste 2 × 80 ${unitLabel('g')}',
      'Colgate Toothpowder 200gm' =>
        'Colgate $itemToothPowder 200 ${unitLabel('g')}',
      'Colgate Total Charcoal Clean' => 'Colgate Total $itemCharcoalToothpaste',
      'Colgate Visible White Toothpaste' =>
        'Colgate Visible White $itemToothpaste',
      'DETTOL SKINCARE SOAP 150 GM PACK OF 4' =>
        'Dettol $itemSkinCareSoap 4 × 150 ${unitLabel('g')}',
      'Dabur Babool Toothpaste - 2 x 175 g' =>
        'Dabur Babool $itemToothpaste 2 × 175 ${unitLabel('g')}',
      'Dettol Original Handwash Refill' =>
        'Dettol Original $itemHandWashRefill',
      'Dettol Original Liquid Handwash' =>
        'Dettol Original $itemLiquidHandWash',
      'Doctor Brand Toilet Cleaner' => 'Doctor Brand $itemToiletCleaner',
      'Dove Cream Beauty Bar' => 'Dove $itemCreamSoap',
      'Dove Serum Beauty Bar' => 'Dove $itemSerumSoap',
      'Eva Wild Deodorant Spray' => 'Eva Wild $itemDeodorantSpray',
      'Everest Chaat Masala' => 'Everest $itemChaatMasala',
      'Everest Chhole Masala' => 'Everest $itemCholeMasala',
      'Everest Dry Mango Powder' => 'Everest $itemDryMangoPowder',
      'Everest Garam Masala' => 'Everest $itemGaramMasala',
      'Everest Saffron' => 'Everest $itemSaffron',
      'Everest Sambhar Masala' => 'Everest $itemSambarPowder',
      'Everest Shahi Biryani Masala' => 'Everest $itemShahiBiryaniMasala',
      'Farmley Cheddar Cheese Makhana' =>
        'Farmley $itemCheddarCheeseFlavouredFoxNuts',
      'Fogg-Fragrance Body Spray-Marco' => 'Fogg Marco $itemBodySpray',
      'Fortune Biryani Special Basmati Rice' =>
        'Fortune $itemSpecialBasmatiRiceForBiryani',
      'Ghadi Detergent Powder' => 'Ghadi $itemDetergentPowder',
      'Ghee Sachet 500 ml' => 'Nandini $itemGheePouch 500 ${unitLabel('ml')}',
      'Good Day Cashew' => 'Good Day $itemCashewBiscuits',
      "Haldiram's Bhujia Sev" => "Haldiram's $itemBhujiaSev",
      'Harpic Flushmatic Aquamarine Twin Pack' =>
        'Harpic Flushmatic Aquamarine $itemTwinPack',
      'Himalaya Active Fresh Gel Toothpaste' =>
        'Himalaya Active Fresh $itemGelToothpaste',
      'Himalaya Anti Hair Fall Shampoo' => 'Himalaya $itemAntiHairFallShampoo',
      'Himalaya Foot Care Cream' => 'Himalaya $itemFootCareCream',
      'Himalaya Gentle Baby Shampoo' => 'Himalaya $itemGentleBabyShampoo',
      'Himalaya Purifying Neem Face Wash' => 'Himalaya $itemNeemFaceWash',
      'Kapiva Amla Juice' => 'Kapiva $itemAmlaJuice',
      "Kellogg's Strawberry Corn Flakes" =>
        "Kellogg's $itemStrawberryCornFlakes",
      'LUX Soft touch 100G' => 'Lux Soft Touch $itemSoap 100 ${unitLabel('g')}',
      'Lifebuoy Total Soap' => 'Lifebuoy Total $itemSoap',
      'Listerine Original Mouthwash' => 'Listerine Original $itemMouthwash',
      'Maggi 2-Minute Special Masala Noodles' =>
        'Maggi $itemSpecialMasalaNoodles',
      'Maggi Cheese Pazzta' => 'Maggi $itemCheesePasta',
      'Maggi Cheesy Tomato Pazzta' => 'Maggi $itemCheeseAndTomatoPasta',
      'Maggi Veg Atta Noodles' => 'Maggi $itemVegetableWheatNoodles',
      'MasterChow Dark Soya Sauce' => 'MasterChow $itemDarkSoySauce',
      'NABATI RCE 30G' => 'Nabati $itemCheeseWafer 30 ${unitLabel('g')}',
      'NEW NIHAR NATURALS SHANTI BADAM AMLA KESH TEL 500ML' =>
        'Nihar Naturals Shanti $itemAlmondAndAmlaHairOil 500 ${unitLabel('ml')}',
      'Nescafe Classic Coffee Pouch' => 'Nescafe Classic $itemCoffeePouch',
      'Odomos Mosquito Repellent Gel' => 'Odomos $itemMosquitoRepellentGel',
      'Organic Tattva Jaggery Powder' => 'Organic Tattva $itemJaggeryPowder',
      'Palmolive Sea Mineral Hand Wash' => 'Palmolive $itemSeaMineralHandWash',
      'Pansari Signature Basmati Rice' => 'Pansari Signature $itemBasmatiRice',
      'Paras Gold Cow Ghee' => 'Paras Gold $itemCowGhee',
      'Parle Magix Chocolate Biscuits' => 'Parle Magix $itemChocolateBiscuits',
      'Parle-G Glucose Biscuits' => 'Parle-G $itemGlucoseBiscuits',
      'Patanjali Cow Ghee' => 'Patanjali $itemCowGhee',
      'Patanjali Marie Biscuits' => 'Patanjali $itemMarieBiscuits',
      'Pears Pure & Gentle Value Pack' =>
        'Pears Pure & Gentle $itemSoapValuePack',
      'Pepsodent Germicheck - 2 x 150 g' =>
        'Pepsodent Germicheck $itemToothpaste 2 × 150 ${unitLabel('g')}',
      'Real Apple Fruit Drink' => 'Real $itemAppleDrink',
      'Sensodyne Fresh Gel Toothpaste' => 'Sensodyne Fresh Gel $itemToothpaste',
      'Sensodyne Fresh Mint Toothpaste' =>
        'Sensodyne Fresh Mint $itemToothpaste',
      'Society Pure CTC Leaf Tea' => 'Society $itemPureCTCTea',
      'Spraymintt Icymint Mouth Freshener' =>
        'Spraymintt Icymint $itemMouthFreshener',
      'Surf Excel Matic Front Load Liquid' =>
        'Surf Excel Matic $itemLiquidDetergentForFrontLoadingMachines',
      'Surf Excel Matic Top Load Liquid' =>
        'Surf Excel Matic $itemLiquidDetergentForTopLoadingMachines',
      'Tata Copper+ Water 1 L' => 'Tata Copper+ $itemWater 1 ${unitLabel('L')}',
      'Tata Copper+ Water 500 ml' =>
        'Tata Copper+ $itemWater 500 ${unitLabel('ml')}',
      'Tata Sampann 7-in-1 Seed & Nut Mix' =>
        'Tata Sampann $itemMixOfSevenSeedsAndNuts',
      'Tata Tea Agni Elaichi Chai' => 'Tata Tea Agni $itemCardamomTea',
      'Tilsona Gold Sesame Oil' => 'Tilsona Gold $itemSesameOil',
      'Top Ramen Masala Noodles' => 'Top Ramen $itemMasalaNoodles',
      'VW O2 PEPPERMINT SPARKLE 50G' =>
        'Colgate Visible White O2 $itemPeppermintToothpaste 50 ${unitLabel('g')}',
      'Vanish All in One Sachet' => 'Vanish All in One $itemSachet',
      'Vanish Oxi Action Powder' => 'Vanish Oxi Action $itemStainRemovalPowder',
      'Vim Dishwash Liquid Refill' => 'Vim $itemDishwashingLiquidRefill',
      'Vim Lemon Dishwash Liquid' => 'Vim $itemLemonDishwashingLiquid',
      'Vim Ultra Pro Lavender Floor Cleaner' =>
        'Vim Ultra Pro $itemLavenderFloorCleaner',
      'Vim Ultra Pro Lemon Floor Cleaner' =>
        'Vim Ultra Pro $itemLemonFloorCleaner',
      'Yardley London English Rose Body Lotion' =>
        'Yardley London $itemEnglishRoseBodyLotion',
      _ => name,
    };
  }
}
