/// Environment HTTP (dev/staging/prod) dan variabel rahasia.
///
/// Environment disimpan di preferensi privat aplikasi, bukan di file proyek,
/// supaya token tidak ikut ter-commit. Nilai bertanda [HttpEnvVariable.secret]
/// tidak ditampilkan di UI dan disamarkan saat muncul di ringkasan request.
library;

import 'dart:convert';

class HttpEnvVariable {
  const HttpEnvVariable({
    required this.name,
    required this.value,
    this.secret = false,
  });

  final String name;
  final String value;
  final bool secret;

  HttpEnvVariable copyWith({String? name, String? value, bool? secret}) {
    return HttpEnvVariable(
      name: name ?? this.name,
      value: value ?? this.value,
      secret: secret ?? this.secret,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'value': value,
        'secret': secret,
      };

  static HttpEnvVariable fromJson(Map<String, Object?> json) {
    return HttpEnvVariable(
      name: '${json['name'] ?? ''}',
      value: '${json['value'] ?? ''}',
      secret: json['secret'] == true,
    );
  }
}

class HttpEnvironment {
  const HttpEnvironment({
    required this.id,
    required this.name,
    required this.variables,
  });

  final String id;
  final String name;
  final List<HttpEnvVariable> variables;

  /// Variabel yang dipakai untuk mengganti `{{nama}}`.
  Map<String, String> get asMap => <String, String>{
        for (final variable in variables)
          if (variable.name.trim().isNotEmpty)
            variable.name.trim(): variable.value,
      };

  List<String> get secretValues => <String>[
        for (final variable in variables)
          if (variable.secret && variable.value.isNotEmpty) variable.value,
      ];

  HttpEnvironment copyWith({
    String? id,
    String? name,
    List<HttpEnvVariable>? variables,
  }) {
    return HttpEnvironment(
      id: id ?? this.id,
      name: name ?? this.name,
      variables: variables ?? this.variables,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'variables': <Object?>[
          for (final variable in variables) variable.toJson(),
        ],
      };

  static HttpEnvironment fromJson(Map<String, Object?> json) {
    final rawVariables = json['variables'];
    final variables = <HttpEnvVariable>[];
    if (rawVariables is List) {
      for (final item in rawVariables) {
        if (item is Map) {
          variables.add(
            HttpEnvVariable.fromJson(Map<String, Object?>.from(item)),
          );
        }
      }
    }
    return HttpEnvironment(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      variables: variables,
    );
  }
}

/// Tiga environment contoh yang siap dipakai.
List<HttpEnvironment> defaultHttpEnvironments() {
  return const <HttpEnvironment>[
    HttpEnvironment(
      id: 'env-dev',
      name: 'Development',
      variables: <HttpEnvVariable>[
        HttpEnvVariable(name: 'baseUrl', value: 'http://10.0.2.2:3000'),
        HttpEnvVariable(name: 'token', value: '', secret: true),
      ],
    ),
    HttpEnvironment(
      id: 'env-staging',
      name: 'Staging',
      variables: <HttpEnvVariable>[
        HttpEnvVariable(name: 'baseUrl', value: 'https://staging.example.com'),
        HttpEnvVariable(name: 'token', value: '', secret: true),
      ],
    ),
    HttpEnvironment(
      id: 'env-prod',
      name: 'Production',
      variables: <HttpEnvVariable>[
        HttpEnvVariable(name: 'baseUrl', value: 'https://api.example.com'),
        HttpEnvVariable(name: 'token', value: '', secret: true),
      ],
    ),
  ];
}

String encodeHttpEnvironments(List<HttpEnvironment> environments) {
  return jsonEncode(<Object?>[
    for (final environment in environments) environment.toJson(),
  ]);
}

List<HttpEnvironment> decodeHttpEnvironments(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return const <HttpEnvironment>[];
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const <HttpEnvironment>[];
    }
    final environments = <HttpEnvironment>[];
    for (final item in decoded) {
      if (item is Map) {
        final environment = HttpEnvironment.fromJson(
          Map<String, Object?>.from(item),
        );
        if (environment.id.isNotEmpty) {
          environments.add(environment);
        }
      }
    }
    return environments;
  } catch (_) {
    return const <HttpEnvironment>[];
  }
}

/// Menyamarkan nilai rahasia di teks yang akan ditampilkan.
///
/// Nilai terpanjang diganti lebih dulu supaya token yang merupakan bagian dari
/// token lain tidak meninggalkan sisa karakter.
String maskHttpSecrets(String text, Iterable<String> secrets) {
  final values = secrets.where((value) => value.isNotEmpty).toSet().toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  var result = text;
  for (final value in values) {
    result = result.replaceAll(value, '••••••');
  }
  return result;
}
