# Glosario de nombres de repos (R-NAMES-01)

Usado por la regla `R-NAMES-01` (`ai-tools/rules/reference-names-not-codes.md`).
Instalado como `~/.agents/glossary/repo-names.md` (symlink a este archivo).

Si un código no está aquí: búscalo en el repo (directorio, `README`, remoto) y
agrégalo, o pregunta. **Nunca lo adivines.**

Las descripciones salen del `README`, `mix.exs` o el código de cada repo del
workspace WeniaCustomers (diciembre 2026).

## WeniaCustomers

| Código | Nombre completo | Qué es |
|---|---|---|
| `SRV_0006` | `SRV_0006_customers_chat_processor` | Servicio `customers_chat_processor`: procesa el chat de clientes (HTTP, AMQP y Redis). |
| `SRV_0007` | `SRV_0007_accounts` | Servicio `accounts`: funcionalidades de las cuentas de usuarios Wenia. |
| `SRV_0009` | `SRV_0009_users` | Servicio `users`: crea usuarios en el OMS y en la base de datos mediante adaptadores. |
| `SRV_0015` | `SRV_0015_wenbot_webhook` | Servicio `wenbot_webhook`: webhook de Wenbot (HTTP y AMQP). |
| `SRV_0016` | `SRV_0016_sengrid_adapter` | Adaptador de SendGrid (`sendgrid_adapter`) para el dominio de notificaciones; el nombre del repo dice `sengrid` (sic). |
| `SRV_0018` | `SRV_0018_user_access` | Servicio `user_access`: gestiona el acceso de usuarios a la plataforma Wenia. |
| `SRV_0019` | `SRV_0019_user_validation` | Servicio `user_validation`: validación de usuarios en el onboarding. |
| `SRV_0020` | `SRV_0020_metamap-webhook` | Webhook de Metamap: procesa los eventos que envía Metamap. |
| `SRV_0021` | `SRV_0021_exchange_backend_for_frontend` | Backend for frontend (BFF) de la app Wenia Exchange. |
| `SRV_0033` | `SRV_0033_user-engagement-processor` | Procesador de eventos de user engagement hacia proveedores (por ejemplo, Braze). |
| `SRV_0039` | `SRV_0039_b2b_layer` | Capa B2B (`b2b_layer`): API para consumidores B2B (quotes, transferencias con idempotencia, control de acceso por consumidor). |
| `SRV_0041` | `SRV_0041_wenia_b2b_db_migrations` | Migraciones centralizadas de la base de datos B2B. |
| `SRV_0051` | `SRV_0051_kyc_service` | Servicio KYC (Know Your Customer): flujos e integraciones KYC por HTTP. |
| `SRV_0054` | `SRV_0054_wenia_connect_webhook_notifier` | Notificador de webhooks de Wenia Connect: entrega los webhooks registrados por consumidores. |
| `SRV_0059` | `SRV_0059_customers_legal_entity` | Servicio de persona jurídica (`LegalEntity_Service`): onboarding de empresas y sistema de registro de sus datos aprobados. |
| `SRV_0074` | `SRV_0074_user_management` | Servicio `user_management`: adaptador de AlphaPoint para registro, autenticación y MFA de usuarios. |
| `SRV_0084` | `SRV_0084_core_accounts` | Servicio `core_accounts`: cuentas core, transferencias internas y consumo SQS de `user.imported` de la migración. |
| `SRV_0086` | `SRV_0086_reference_service` | Servicio de referencia (`reference_service`): configuración de referencia centralizada y versionada (por ejemplo, recetas de validación de onboarding por jurisdicción). |
| `APP_0001` | `APP_0001_wenia_exchange_app` | App Wenia Exchange (Flutter). |
| `APP_0001` | `APP_0001_wenia_exchange_app-qa-e2e` | Worktree de la app Wenia Exchange para pruebas QA end-to-end (Patrol); mismo remoto que `APP_0001_wenia_exchange_app`. |
| `LIB_0001` | `LIB_0001_wenia_elixir_toolkit` | Toolkit Elixir de Wenia (`WeniaCommons`): librería compartida por los servicios Elixir (clientes HTTP, Redis, etc.). |
| `GITOPS_0002` | `GITOPS_0002_exchange_apps_dev` | Repo GitOps (Argo CD) de las apps Exchange en dev. |
| `GITOPS_0003` | `GITOPS_0003_exchange_apps_qa` | Repo GitOps (Argo CD) de las apps Exchange en QA. |
| `GITOPS_0004` | `GITOPS_0004_exchange_apps_prod` | Repo GitOps (Argo CD) de las apps Exchange en producción. |
| `IAC_0012` | `IAC_0012_central_infrastructure_exchange` | Infraestructura como código (IaC) central de Wenia Exchange; su `README` dice `IAC_0011` en el título, el remoto es `IAC_0012`. |

Nota: `APP_0001` corresponde a dos checkouts; usa siempre el nombre completo.
