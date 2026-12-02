/// Choices of the forms (same values and Spanish labels as the API and the website).
class Option {
  const Option(this.value, this.label);

  final String value;
  final String label;
}

abstract final class Options {
  static const guardianDocuments = [
    Option('CC', 'Cédula de ciudadanía'),
    Option('CE', 'Cédula de extranjería'),
    Option('PPT', 'Permiso por protección temporal'),
    Option('PA', 'Pasaporte'),
  ];
  static const playerDocuments = [
    Option('TI', 'Tarjeta de identidad'),
    Option('RC', 'Registro civil'),
    Option('NUIP', 'NUIP'),
    Option('PPT', 'Permiso por protección temporal'),
    Option('PA', 'Pasaporte'),
  ];
  static const relationships = [
    Option('mother', 'Madre'),
    Option('father', 'Padre'),
    Option('grandparent', 'Abuelo(a)'),
    Option('uncle_aunt', 'Tío(a)'),
    Option('sibling', 'Hermano(a)'),
    Option('legal_guardian', 'Tutor legal'),
    Option('other', 'Otro'),
  ];
  static const sexes = [Option('F', 'Femenino'), Option('M', 'Masculino')];
  static const schoolShifts = [
    Option('morning', 'Mañana'),
    Option('afternoon', 'Tarde'),
    Option('full_day', 'Jornada única'),
  ];
  static const bloodTypes = ['O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-'];
  static const months = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];
  static const paymentMethods = [Option('nequi', 'Nequi'), Option('cash', 'Efectivo')];

  static String label(List<Option> options, String? value) =>
      options.where((o) => o.value == value).map((o) => o.label).firstOrNull ?? (value ?? '—');
}
