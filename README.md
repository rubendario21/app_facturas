<p align="center">
  <img src="assets/icon/icon.png" alt="Ícono de Facturas" width="112">
</p>

<h1 align="center">Facturas</h1>

<p align="center">
  Facturación y cobros para equipos pequeños: facturas, abonos y recibos en PDF,<br>
  con trabajo sin conexión y sincronización entre todos los dispositivos.
</p>

<p align="center">
  <img alt="Flutter 3.47" src="https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white">
  <img alt="Dart 3" src="https://img.shields.io/badge/Dart-3-0175C2?logo=dart&logoColor=white">
  <img alt="Android" src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white">
  <img alt="Funciona sin conexión" src="https://img.shields.io/badge/sin%20conexi%C3%B3n-s%C3%AD-2E3A8C">
  <img alt="Versión 1.2.0" src="https://img.shields.io/badge/versi%C3%B3n-1.2.0-2E3A8C">
</p>

---

## Contenido

- [Funciones](#funciones)
- [Cómo funciona](#cómo-funciona)
- [Primer uso](#primer-uso)
- [Desarrollo](#desarrollo)
- [Generar el APK](#generar-el-apk)
- [iPhone e iOS](#iphone-e-ios)
- [Pruebas](#pruebas)
- [Estructura del proyecto](#estructura-del-proyecto)

## Funciones

| | |
|---|---|
| **Facturas** | Cliente, fechas, conceptos, IVA y observaciones. Se editan mientras no tengan pagos. |
| **Abonos y pagos** | Pago total o parcial con historial. La factura queda pagada cuando los pagos cubren el total. |
| **Anulaciones** | Un administrador puede anular una factura (y con ella todos sus pagos) o un pago concreto, indicando el motivo. Quedan en el historial con el sello *ANULADA* / *ANULADO*. |
| **PDF** | Factura y recibo de cada pago (`RC-0001`) con el logo del negocio, listos para imprimir o compartir. |
| **Sin conexión** | Todo se guarda en el móvil. Una factura creada sin señal queda como *borrador* y recibe su número (`F-0001`) al sincronizar. |
| **Equipo** | Varias personas comparten las mismas facturas. Si dos cobran a la vez y se supera el saldo, el servidor lo impide y la app lo avisa. |
| **Varios negocios** | Una persona puede trabajar en varios negocios y cambiar entre ellos. Cada uno tiene sus propios datos, emisor y numeración. |
| **Roles** | Los *miembros* facturan y cobran; los *administradores* además gestionan el emisor y pueden eliminar pagos. |
| **Apariencia** | Modo claro, oscuro o el del sistema. Tipografía IBM Plex Sans con cifras alineadas. |

> [!NOTE]
> El equipo, las contraseñas y los negocios se gestionan desde el **portal web**, que también permite facturar desde el navegador (por ejemplo, desde un iPhone). El servidor y el portal están en el repositorio de la API.

## Cómo funciona

La app guarda una copia local de los datos de cada negocio y una **cola de cambios**. Al haber conexión, envía sus cambios al servidor y recibe los de los demás dispositivos. El servidor numera las facturas y los recibos y valida los pagos, así que nunca se repite un número ni se cobra de más.

```mermaid
flowchart LR
    subgraph Movil["📱 App (cada dispositivo)"]
        UI[Pantallas] --> DB[(Base local<br/>por negocio)]
        DB --> Q[Cola de cambios]
    end
    Q -- "POST /sync<br/>(envía cambios)" --> API
    API -- "cambios de los demás<br/>números asignados" --> DB
    subgraph Servidor["☁️ Servidor (tu dominio)"]
        API[API PHP] --> SQL[(MariaDB)]
        WEB[Portal web /admin] --> SQL
    end
```

Lo que se sincroniza: facturas, pagos y datos del emisor. La app sincroniza al abrirse, tras cada cambio, cada minuto y al deslizar hacia abajo en la lista. El icono de la nube muestra el estado: sincronizado, cambios pendientes, sin conexión o error.

## Primer uso

> [!NOTE]
> En este documento, `tu-dominio.com` representa el **dominio registrado** del servidor. La dirección que la app trae por defecto se define en `lib/services/api_client.dart` (`defaultServerUrl`): cámbiala por la de tu servidor antes de generar el APK.

1. Instala el APK. El campo **Servidor** ya viene con la dirección del servidor de producción.
2. Inicia sesión con tu usuario.
   - Si el servidor está vacío, la app pide crear el primer negocio. Esa cuenta será la de **superadministrador**.
   - Si trabajas en varios negocios, eliges con cuál empezar; luego cambias desde *Perfil* o tocando el nombre del negocio.
3. Si el dispositivo tenía facturas de una versión anterior, la app pregunta si **subirlas** al servidor (conservando sus números y pagos) o descartarlas.

> [!TIP]
> Los usuarios del equipo los crea un administrador en el portal web: `https://tu-dominio.com/admin`.

## Desarrollo

**Requisitos**

- Flutter 3.47 o superior, con Dart 3.
- Android SDK con NDK 28.2 (ver *Emular en Android* más abajo).
- Para probar en Windows, el **Modo de desarrollador** de Windows activado.

> [!WARNING]
> Con Java 25, la herramienta de Android no reconoce la versión. Define la variable de entorno `SKIP_JDK_VERSION_CHECK=1` antes de compilar.

**Ejecutar**

```powershell
flutter pub get

flutter run -d windows                                  # Windows, ventana tamaño móvil
flutter emulators --launch Medium_Phone_API_37.0        # abrir el emulador de Android
flutter run                                             # en el emulador (o un móvil conectado)
```

**Emular en Android (Android Studio)**

Una sola vez, en Android Studio → *More Actions → SDK Manager* → pestaña *SDK Tools*, instala:

- Android SDK Command-line Tools (latest)
- Android SDK Platform-Tools y Android Emulator
- NDK (Side by side) **28.2.13676358** (marca *Show Package Details* para ver la versión)

Luego, en *Device Manager*, crea un dispositivo virtual (por ejemplo, un Pixel con imagen **x86_64 con Google APIs**).

El SDK de Flutter viene dentro del proyecto (`app_facturas\flutter`), así que los comandos se ejecutan desde la carpeta `app_facturas`:

```powershell
cd C:\wamp64\www\AppFactura\app_facturas

# Comprobar que todo está bien (debe salir "No issues found!")
.\flutter\bin\flutter doctor -v

# Ver los emuladores creados y abrir uno
.\flutter\bin\flutter emulators
.\flutter\bin\flutter emulators --launch Medium_Phone_API_37.0

# Con el emulador ya encendido: descargar dependencias y ejecutar la app
.\flutter\bin\flutter pub get
.\flutter\bin\flutter run
```

Mientras la app corre, en la terminal: `r` aplica los cambios al instante (hot reload), `R` reinicia la app y `q` la cierra. La primera compilación tarda varios minutos (descarga Gradle y dependencias); las siguientes son mucho más rápidas.

Para ejecutarla desde Android Studio en lugar de la terminal: instala el plugin **Flutter** (*Settings → Plugins*), indica como Flutter SDK la carpeta `C:\wamp64\www\AppFactura\app_facturas\flutter` (*Settings → Languages & Frameworks → Flutter*), abre la carpeta `app_facturas`, elige el emulador en la barra superior y pulsa ▶ *Run*.

> [!TIP]
> Para no escribir `.\flutter\bin\` cada vez, añade `C:\wamp64\www\AppFactura\app_facturas\flutter\bin` al `Path` de tu usuario y abre una terminal nueva; después basta con `flutter run`.

Si Flutter no encuentra el Android SDK: `.\flutter\bin\flutter config --android-sdk "$env:LOCALAPPDATA\Android\Sdk"`.

Para que la app del emulador use la API local de WAMP, en la pantalla de inicio de sesión escribe como servidor `http://10.0.2.2/AppFactura/facturas_api/public` (ver la tabla siguiente).

**Servidor local**

| Dónde se prueba | Dirección del servidor |
|---|---|
| Windows, con Apache de WAMP | `http://localhost/AppFactura/facturas_api/public` |
| Emulador de Android, con Apache de WAMP | `http://10.0.2.2/AppFactura/facturas_api/public` (`10.0.2.2` es el PC visto desde el emulador) |
| Móvil en la misma red Wi-Fi | `http://IP-DEL-PC:8080` (con `php -S 0.0.0.0:8080 -t public public/index.php` en la API) |

> [!IMPORTANT]
> Las direcciones `http://` solo funcionan en compilaciones de **depuración**. El APK de producción solo se conecta por **HTTPS**.

## Generar el APK

```powershell
flutter build apk --release
```

Se genera **un único APK universal** en `build/app/outputs/flutter-apk/` con el nombre de la app y la versión de `pubspec.yaml`, por ejemplo `Vendora-1.5.0.apk` (unos 64 MB; al lado queda también `app-release.apk`, el mismo archivo con el nombre de Flutter). Para cambiar la versión, edita `version:` en `pubspec.yaml`; el nombre del archivo está en `android/app/build.gradle.kts`. Incluye las versiones de 32 y 64 bits y se instala en cualquier teléfono Android 7.0 o superior.

> [!WARNING]
> **No repartas APK separados por procesador** (`--split-per-abi`). Muchos móviles económicos, como el Samsung Galaxy A04, traen Android de **32 bits** aunque su procesador sea de 64, y rechazan el APK `arm64-v8a` con el mensaje *"no es compatible con el teléfono"*. El APK `x86_64` solo sirve para emuladores. Además, los APK separados usan otra numeración interna de versión (1002, 2002…), y mezclarlos con el universal impide actualizar.

Antes de cada entrega:

- **Sube la versión** en `pubspec.yaml` (por ejemplo, `version: 1.1.1+3`). El número tras el `+` debe aumentar siempre para que Android lo instale como actualización.
- **Firma siempre con la misma clave** (ver abajo). Así la actualización se instala encima sin perder datos. Si la clave cambia, Android dice *"No se instaló la app"* y habrá que desinstalarla en cada móvil.

### Clave de publicación

El APK de release se firma con la clave de Vendora, no con la de depuración de Android Studio (esa cambia al reinstalar o cambiar de PC). La configuración está en `android/key.properties` y la clave en un archivo `.jks`; **ninguno de los dos se sube al repositorio**. Sin ellos, `flutter build apk --release` se detiene con el aviso *"Falta android/key.properties"*.

**Crear la clave (una sola vez).** En PowerShell, pon la contraseña cuando la pida y apúntala:

```powershell
New-Item -ItemType Directory -Force C:\Users\ruben\claves
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v -keystore C:\Users\ruben\claves\vendora.jks -keyalg RSA -keysize 2048 -validity 10000 -alias vendora -dname "CN=Vendora"
```

Después copia `android/key.properties.example` como `android/key.properties` y escribe la contraseña en `storePassword` y `keyPassword` (es la misma).

> [!CAUTION]
> **Guarda una copia de `vendora.jks` y de `key.properties`** fuera de este PC (un USB, tu nube). Si se pierden, ninguna actualización se podrá instalar encima de la app y habrá que desinstalarla en todos los teléfonos.

**En otro PC:** copia el `.jks` y `key.properties` de tu copia de seguridad (ajusta `storeFile` si la ruta cambia).

La versión 1.5.0 fue la primera con esta clave: quien tenía una versión anterior tuvo que sincronizar, desinstalar e instalar una vez.

## iPhone e iOS

La app de iOS todavía no se distribuye. Quienes usan iPhone trabajan desde el **portal web** con el *acceso web* activado por su administrador; ahí pueden facturar, registrar pagos e imprimir en PDF.

El proyecto ya tiene la carpeta `ios/` preparada, con el ícono y los permisos. Para compilarla hace falta un Mac o un servicio como Codemagic (ver `codemagic.yaml`).

## Pruebas

```powershell
flutter analyze
flutter test
flutter test test/sync_integration_test.dart --dart-define=API_URL=http://127.0.0.1:8080
```

| Prueba | Qué comprueba |
|---|---|
| `invoice_test` | Totales, saldo, redondeos y formato de moneda |
| `invoice_repository_test` | Borradores, cola de cambios y datos que llegan del servidor |
| `migration_test` | Que actualizar desde una versión antigua no pierde facturas, conceptos ni pagos |
| `pdf_service_test` | Generación de facturas y recibos en PDF |
| `sync_integration_test` | Varios dispositivos y negocios contra la API real: conflictos de pagos, permisos y cambio de negocio |

> [!CAUTION]
> La prueba de integración crea usuarios y facturas. Ejecútala siempre contra una **base de datos de pruebas vacía**, nunca contra la de producción.

## Estructura del proyecto

<details>
<summary>Ver la estructura</summary>

```
lib/
├── main.dart                 arranque, tema claro/oscuro, vista previa de móvil
├── models/                   Invoice, InvoiceItem, Payment, Issuer
├── data/
│   ├── database_helper.dart  base local por negocio (sqflite) y migraciones
│   ├── outbox.dart           cola de cambios pendientes de enviar
│   ├── invoice_repository.dart
│   └── issuer_repository.dart
├── services/
│   ├── api_client.dart       peticiones HTTP y servidor por defecto
│   ├── auth_service.dart     inicio de sesión, negocio actual y cambio de negocio
│   ├── sync_service.dart     sincronización con el servidor
│   └── pdf_service.dart      factura y recibo en PDF
├── screens/                  login, elegir negocio, inicio, detalle, formulario, emisor, perfil
├── theme/app_theme.dart      colores, tipografía y modos claro/oscuro
└── widgets/                  estado de factura, sincronización y diálogos
assets/
├── fonts/                    IBM Plex Sans (app y PDF)
└── icon/                     ícono de la app
test/                         pruebas automáticas
```

</details>
