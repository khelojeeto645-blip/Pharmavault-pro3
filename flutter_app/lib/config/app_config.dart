class AppConfig {
  static const String appName = 'PharmaVault Pro';
  static const String appVersion = '1.0.0';
  static const String creatorName = 'Himanshu Singh';

  // Verified Admin Gmail ID (enforced in Firestore rules & custom claims)
  static const String adminEmail = 'himanshu.singh@pharmavault.in';

  static const int defaultPaidPriceInr = 150;
  static const int defaultCoinCost = 500;
  static const int quizCorrectRewardCoins = 10;

  static const String workerBaseUrl = 'https://api.pharmavault.workers.dev';
  static const String razorpayKeyId = 'rzp_test_REPLACE_WITH_YOUR_KEY';
}
