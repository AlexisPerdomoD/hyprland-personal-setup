# KNOWLEDGE.md — Seguridad del entorno

Criterio y modelo de amenaza de esta máquina (Arch + Wayland, un solo usuario,
equipo de desarrollo personal). No es un checklist: cada medida se evalúa con
tres preguntas —**qué hace, qué ataca y si aplica acá**—.

La idea central: la seguridad depende de **quién puede tocar la máquina** y de
**qué puede hacer un proceso después de ejecutarse**. En este equipo no hay
servicios expuestos a la red; el riesgo real es que algo que ejecuto se escape
de su lugar, o que me roben / pierda el equipo.

## Estado verificado (2026-12-26)

Instantánea tomada con comandos de solo lectura. Los números cambian: verificar
con [Comandos de referencia](#comandos-de-referencia) antes de decidir.

| Ítem | Estado | Verificación |
| --- | --- | --- |
| Repos configurados | `core`, `extra`, `multilib` · `SigLevel = Required DatabaseOptional` | `/etc/pacman.conf` |
| Paquetes | 1310 nativos · 19 AUR | `pacman -Qn \| wc -l` · `pacman -Qm` |
| Huérfanos | 9 nativos (`electron42` 334 MiB, `quickshell`, ~1 MiB de libdeps) | `pacman -Qdt` |
| Red | Sin puertos TCP escuchando · `sshd` inactive · `nftables`/`iptables` disabled | `ss -tulpn` |
| Cifrado y arranque | `/` = `/dev/nvme0n1p2 ext4` **sin LUKS** · Secure Boot **disabled** · TPM2 disponible · GRUB 2.14 sin boot counting ni UKI | `findmnt /` · `bootctl status` |
| Privilegios | Usuario en `docker` y `wheel` · `docker.service` active | `id` · `systemctl is-active docker` |
| Sysctl | `/etc/sysctl.d/` vacío · `kptr_restrict=0`, `suid_dumpable=2`, `rp_filter=0` · ya OK: `dmesg_restrict=1`, `unprivileged_bpf_disabled=2`, `ptrace_scope=1`, `fs.protected_*=1` | `sysctl <clave>` |
| Macros | AppArmor `5.0.2-2` instalado pero Disabled · `auditd` disabled | `systemctl is-enabled apparmor` |
| Cuenta | Clave sin expiración (`99999` días), último cambio 2025-12-27 | `passwd -S "$USER"` |
| Keyring | `archlinux-keyring 20261204-1` al día | `pacman -Qi archlinux-keyring` |

**Ojo con `quickshell`:** aparece como huérfano en `pacman -Qdt`, pero
DankMaterialShell lo usa. No eliminarlo con `pacman -Rns` sin revisar antes.

## Las medidas, explicadas

### 1. Firewall (`nftables`) — *prescindible por ahora, barato*

**Qué.** Un portero en la puerta de red: `input drop` = nadie de afuera entra
salvo lo autorizado; vos sí podés salir. Ya existe `/etc/nftables.conf`.

**Por qué.** Sin portero, cualquier programa que levante un puerto queda
visible a todo el WiFi o la LAN. Hoy no hay puertos, pero basta levantar
`ollama` en `0.0.0.0:11434`, un `docker compose -p 8080:8080` o un dev server
en una red compartida para exponerlo.

**Acá.** No hay nada escuchando y `sshd` está apagado, así que no es urgente.
Se vuelve imprescindible en WiFi público o en cuanto se publique un puerto.
Cuesta ~20 líneas y no genera fricción: conviene igual.

### 2. Sysctl de endurecimiento — *marginal, opcional*

**Qué.** Perillas del kernel que el firewall no toca: no cierran puertos,
tapan pistas y desactivan comportamientos permisivos.

**Por qué.**
- `kernel.kptr_restrict=2`: oculta direcciones del kernel en `/proc/kallsyms`
  a no-root. En `0` deja pistas que facilitan explotar un bug del kernel.
- `fs.suid_dumpable=0`: evita que un binario con `setuid` (`sudo`, `su`) vuelque
  su memoria al caer; ese volcado puede contener tokens o claves en RAM.
- `net.ipv4.conf.{all,default}.rp_filter=1`: descarta paquetes con IP de
  origen falsificada. Relevante porque conviven WiFi, VPN y `docker0`.

**Acá.** Apunta a explotación de kernel y suplantación de red, pocos probables
con el kernel actualizado y sin servicios expuestos. Lo más ruidoso ya está
prendido. Es gratis, pero **no cambia el riesgo real**. No desactivar IPv6 ni
`ip_forward` a ciegas: Docker depende de `ip_forward=1`.

### 3. Docker y el grupo `docker` — *el riesgo local más fuerte*

**Qué.** Estar en el grupo `docker` da acceso a `/var/run/docker.sock`, que
**equivale a root**: permite montar `/` dentro de un container y leer o
modificar cualquier archivo. No es un bug, es el diseño.

**Por qué.** Un paquete AUR, un script de un repo o una extensión que se
ejecuta con tu usuario ya tiene ese poder **sin pedir contraseña**. No necesita
explotar nada: solo hablar con el socket.

**Acá.** Docker se usa a diario para los compose de test, así que apagarlo
rompe el flujo. Se puede convivir si:
- solo se corren imágenes propias o de fuentes conocidas,
- no se instalan AUR de manteners desconocidos ni se ejecutan scripts sin leer,
- `docker.service` se levanta cuando hace falta en vez de quedar siempre activo.

Si algún día se corren imágenes de terceros, agentes o MCP que ejecutan
comandos, pasar a **rootless Docker** (`docker-rootless-extras`) o salir del
grupo deja de ser opcional.

### 4. AppArmor — *prescindible en este setup*

**Qué.** Una jaula por programa: limita qué archivos y permisos puede usar
`chromium`, `docker`, `slack`, etc. Aunque la app esté comprometida, no puede
leer `~/.ssh` ni escribir `/etc`. El firewall cuida la red; AppArmor cuida lo
que una app ya dentro puede hacer.

**Por qué.** Contiene aplicaciones que procesan contenido hostil (navegador,
PDFs, mensajería).

**Acá.** En Arch viene **sin perfiles activos** para casi nada de escritorio:
prender el servicio sin perfiles protege poco, y perfiles estrictos pueden
romper Slack o Zoom. Sumado al sandbox nativo de Chromium/Firefox, el retorno
es bajo. Queda diferido.

### 5. Firma de paquetes y disciplina AUR — *`SigLevel` sí, PKGBUILD no*

**Qué.** `Required DatabaseOptional` exige firma válida en cada **paquete** de
los repos oficiales, pero no exige que la **base de datos** del repo esté
firmada. `Required DatabaseRequired` exige ambas. AUR **no tiene firmas**: se
descarga un PKGBUILD y se compila código de GitHub; la confianza es el
maintainer y el upstream.

**Por qué.** Evita que un mirror o proxy comprometido entregue paquetes
adulterados. Revisar el PKGBUILD y su `.install` evita que un `curl | bash`
entre sin verse.

**Acá.** Solo se usan los tres repos oficiales y `archlinux-keyring` está al
día, así que subir `SigLevel` es opcional. **AUR no tiene red de seguridad**:
ahí la revisión del PKGBUILD es la única barrera. Ya se hizo lo más efectivo al
bajar de 27 a 19 paquetes y quedarse con herramientas de uso real.

`install_arch.sh` instala todo desde los repos oficiales con `pacman`, sin AUR
ni helper: cualquier cambio de política de paquetes debe reflejarse ahí.

### 6. Contraseña y login local — *prescindible si no se reusa*

**Qué.** La clave actual no expira y no se rota desde dic 2025. `pam_faillock`
bloquea el login tras varios intentos fallidos.

**Por qué.** Encarece el acceso físico o la fuerza bruta local contra `sudo`.

**Acá.** En un equipo de un solo usuario, un atacante remoto primero tendría
que escalar a este usuario; la contraseña rara vez es el eslabón débil. Si la
clave se reutiliza en otro lado, **rotarla vale más que todos los sysctl**.

### 7. Secure Boot y UKI — *prescindible sin riesgo físico*

**Qué.** Secure Boot verifica con una clave propia que bootloader y kernel son
legítimos **antes de arrancar**. UKI es un único binario firmado (kernel +
initramfs + parámetros) en vez de GRUB cargando piezas sueltas desde `/boot`.

**Por qué.** Protege contra *evil maid*: alguien con acceso físico —o un
rootkit que escribió en `/boot`— reemplaza el kernel y captura la contraseña
al arrancar. Hoy `/boot` es vfat sin firmar y GRUB no hace *boot counting*.

**Acá.** Si el equipo no queda solo en lugares ajenos, el escenario es poco
probable. Es invasivo (enrollar claves en la UEFI, riesgo de no arrancar si se
hace mal) y **sin cifrado de disco no protege los datos en reposo**, solo el
arranque.

### 8. Cifrado de disco (`LUKS`) — *no prescindible*

**Qué.** `/` y `/home` viven cifrados; sin la frase de paso (o TPM2 + PIN),
quien saque el NVMe ve basura en vez de archivos.

**Por qué.** Es la **única** defensa contra robo o pérdida física. Ningún
firewall, sysctl ni AppArmor ayuda si alguien desmonta el disco y lo enchufa en
otra máquina. En este equipo hay tokens, VPNs de clientes, repos privados e
historial: hoy todo está en texto plano sobre ext4.

**Acá.** Es el punto menos prescindible de la lista aunque sea el más
trabajoso. Camino completo: migrar a `LUKS2` + `systemd-cryptenroll` con TPM2
y PIN. Alternativa intermedia sin reciéninstalar: `gocryptfs` o VeraCrypt para
lo sensible mientras se planifica la migración.

## Prioridad para este setup

| Prioridad | Acción | Costo |
| --- | --- | --- |
| Alta | No correr imágenes/scripts dudosos con el usuario en grupo `docker` | Disciplina |
| Alta | Cifrar el disco (LUKS2 + TPM2 + PIN) | Migración / reinstalación |
| Media | `nftables` + `sysctl.d/99-hardening.conf` | ~10 min |
| Media | `SigLevel = Required DatabaseRequired`, revisar paquetes externos | ~5 min + hábito |
| Media | Rotar la contraseña si se reutiliza | ~2 min |
| Baja / diferida | AppArmor en modo *complain*, rootless Docker | Medio |
| Baja / diferida | Secure Boot + UKI firmado con `sbctl` | Alto, con USB de rescate |
| No hacer | `auditd`, SELinux, borrar todo AUR, desactivar IPv6 o `ip_forward` a ciegas | Ruido / rompe flujo |

En una línea: **no hace falta blindaje de red; hace falta cuidar qué código
ejecuta este usuario y cifrar el disco.**

## Comandos de referencia

Solo lectura, para actualizar la instantánea de arriba:

```bash
pacman -Qm                 # paquetes AUR / foreign
pacman -Qdt                # huérfanos (revisar quickshell antes de borrar)
ss -tulpn                  # puertos escuchando
systemctl list-unit-files --state=enabled
findmnt -no SOURCE,FSTYPE,OPTIONS /
bootctl status             # Secure Boot, TPM2, bootloader
passwd -S "$USER"
sysctl kernel.kptr_restrict fs.suid_dumpable net.ipv4.conf.all.rp_filter
```

## Relación con este repo

- `AGENTS.md`: `install_arch.sh` instala vía `pacman` (solo repos oficiales) y
  `void_install.sh` vía XBPS en Void; las decisiones de confianza de paquetes
  viven ahí.
- `DESIGN.md`: bitácora de look & feel. Este archivo no registra cambios
  visuales, así que no entra ahí.
