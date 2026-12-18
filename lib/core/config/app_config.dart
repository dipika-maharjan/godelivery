class AppConfig {
  AppConfig._();
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.godelivery.godokan.com',
  );

  static const String baatomapsApiKey =
      'bpk.YdZs7urbXkXFjpz47tbJE3OjmDG1dKlCIOH8q4nrpk02'; //5000 monthly limit
  static const int baatomapsMonthlyLimit = 5000;

  static const String gallimapsApiKey =
      'c45ae985-cfbe-435b-8260-4851b02e6b21'; //10000 monthly limit
  static const int gallimapsMonthlyLimit = 10000;
}
