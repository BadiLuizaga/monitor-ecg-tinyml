import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../dominio/entidades/medicion_guardada.dart';

abstract class IRepositorioMediciones {
  Future<List<MedicionGuardada>> obtenerMediciones();
  Future<MedicionGuardada?> obtenerUltimaMedicion();
  Future<bool> guardarMedicion(MedicionGuardada medicion);
  Future<bool> eliminarMedicion(String id);
  Future<void> limpiarTodas();
}

class RepositorioMedicionesImpl implements IRepositorioMediciones {
  static const String _claveAlmacenamiento = 'cardioalert_mediciones_guardadas_v1';
  final Future<SharedPreferences> Function() _prefsProvider;
  final List<MedicionGuardada> _cacheEnMemoria = [];
  bool _inicializado = false;

  RepositorioMedicionesImpl({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  Future<void> _asegurarInicializado() async {
    if (_inicializado) return;
    try {
      final prefs = await _prefsProvider();
      final listaJson = prefs.getStringList(_claveAlmacenamiento);
      if (listaJson != null && listaJson.isNotEmpty) {
        _cacheEnMemoria.clear();
        for (final item in listaJson) {
          try {
            final mapa = json.decode(item) as Map<String, dynamic>;
            _cacheEnMemoria.add(MedicionGuardada.fromJson(mapa));
          } catch (e) {
            debugPrint('[CardioAlert] Error al deserializar medición: $e');
          }
        }
        _cacheEnMemoria.sort((a, b) => b.fechaHora.compareTo(a.fechaHora));
      }
      _inicializado = true;
    } catch (e) {
      debugPrint('[CardioAlert] Error al inicializar SharedPreferences: $e');
      _inicializado = true;
    }
  }

  @override
  Future<List<MedicionGuardada>> obtenerMediciones() async {
    await _asegurarInicializado();
    return List.unmodifiable(_cacheEnMemoria);
  }

  @override
  Future<MedicionGuardada?> obtenerUltimaMedicion() async {
    await _asegurarInicializado();
    if (_cacheEnMemoria.isEmpty) return null;
    return _cacheEnMemoria.first;
  }

  @override
  Future<bool> guardarMedicion(MedicionGuardada medicion) async {
    await _asegurarInicializado();
    _cacheEnMemoria.removeWhere((m) => m.id == medicion.id);
    _cacheEnMemoria.insert(0, medicion);
    _cacheEnMemoria.sort((a, b) => b.fechaHora.compareTo(a.fechaHora));

    try {
      final prefs = await _prefsProvider();
      final listaSerializada = _cacheEnMemoria.map((m) => json.encode(m.toJson())).toList();
      return await prefs.setStringList(_claveAlmacenamiento, listaSerializada);
    } catch (e) {
      debugPrint('[CardioAlert] Error persistiendo medición en SharedPreferences: $e');
      return false;
    }
  }

  @override
  Future<bool> eliminarMedicion(String id) async {
    await _asegurarInicializado();
    try {
      _cacheEnMemoria.removeWhere((m) => m.id == id);
      final prefs = await SharedPreferences.getInstance();
      final listaSerializada = _cacheEnMemoria.map((m) => json.encode(m.toJson())).toList();
      return await prefs.setStringList(_claveAlmacenamiento, listaSerializada);
    } catch (e) {
      debugPrint('[CardioAlert] Error al eliminar medición: $e');
      return false;
    }
  }

  @override
  Future<void> limpiarTodas() async {
    await _asegurarInicializado();
    _cacheEnMemoria.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_claveAlmacenamiento);
    } catch (e) {
      debugPrint('[CardioAlert] Error al limpiar mediciones: $e');
    }
  }
}
