// lib/config/app_config.dart
//
// Central backend URL configuration for both Student and Employee portals.

import '../services/login_service.dart';

class AppConfig {
  AppConfig._();

  // Employee Service (FastAPI + Oracle DB)
  static const String employeeService = kApiBaseUrl;

  // Student / Home / Portal Microservices
  static const String linuxIP = '13.62.242.164';
  static const String proxyServer = 'http://56.228.73.210:8080';

  static const String homeservice = 'http://$linuxIP:5001';
  static const String studentservice = 'http://$linuxIP:8001';
  static const String bloggerservice = 'http://$linuxIP:7500';
  static const String ragservice = 'http://$linuxIP:7900';
  static const String chatbotservice = 'http://$linuxIP:7600';
  static const String billingservice = 'http://$linuxIP:8010';
  static const String employeeservice = 'http://$linuxIP:8002';
  static const String meetingservice = 'http://$linuxIP:9000';
  static const String internshipservice = 'http://$linuxIP:5050';
  static const String assetsservice = 'http://$linuxIP:8090';
  static const String onboardingservice = 'http://$linuxIP:8100';
}
