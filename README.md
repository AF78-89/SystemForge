# SystemForge 0.4.1 — Windows x64

Aplicacao PowerShell 5.1 / WPF com tema AimForge Neon Arena. O EXE e um launcher Go que inclui os scripts; nao exige Go no PC do utilizador. Nao assinado digitalmente. Windows 10/11 x64 previsto. Sem instalacao de drivers automatica, sem remocao automatica de residuos de programas, sem temperaturas/GPU live.

## Executar
Abra SystemForge.exe numa pasta do utilizador onde tenha permissao de escrita. Nao e necessario administrador para o uso normal. O EXE oficial esta associado ao repositorio AF78-89/SystemForge. O launcher extrai os scripts numa pasta temporaria e usa PowerShell 5.1.

## Atualizacoes
Verifica automaticamente a release mais recente (incluindo Beta) no arranque (sem administrador), tambem em Settings. Pede confirmacao antes de instalar, descarrega via HTTPS, verifica SHA256 e substitui o EXE depois de fechar; guarda o anterior em `.previous`. Se falhar, feche a app e restaure manualmente esse ficheiro. O SHA256 da mesma release deteta corrupcao, nao protege de comprometimento do repositorio. Proteja a conta GitHub com MFA; para distribuicao profissional use assinatura Authenticode e validacao de assinatura antes de atualizar. Nao use repositorio de terceiros. O updater nao deve ser executado elevado. Repositorios privados nao sao suportados.

## Melhorias 0.4

Monitorizacao suspensa quando minimizado ou durante tarefas; resumo de limpeza, dispositivos com problemas, maiores consumidores de memoria e abertura de local de resultados.

## Melhorias 0.3

Graficos de CPU/RAM/disco (40 amostras), reutilizacao do runspace de monitorizacao, pesquisa com debounce de 300 ms, virtualizacao de tabelas, exportacao CSV, inventario de hardware e estado de saude de discos, revisao de localizacao de instalacao. Nao existem benchmarks em Windows.

## Validacao
EXE cross-compilado em Linux, XML validado. WPF, PowerShell, instalacao de updates e workflow ainda necessitam de testes reais no Windows. Teste numa VM e faca backup antes de operacoes destrutivas. O inventario de residuos e apenas uma revisao da localizacao e chave do programa selecionado, nao uma detecao completa apos desinstalacao.

### v0.4.1
New application icon, branded sidebar, Windows executable icon and desktop shortcut.

## 0.5.0 Public Beta

- Current-user startup entries: disable with JSON backup and restore without overwriting existing entries.
- Selected official Windows Update drivers: administrator, backup and restore-point request required; updates requiring license acceptance or interaction must use Windows Update.
- GPU engine counters and ACPI thermal zones when supported (not CPU/GPU core temperatures).
- Native SFC and DISM repair with confirmation.
- Refined dashboard and page-title transition.

Windows runtime validation is required. Advanced residual removal, driver rollback UI and custom gaming profiles are not complete.

## 0.6.0 Branding Update
Flat icon matching AimForge proportions, updated executable and window branding. Create a desktop shortcut from Settings.

## 0.6.0 Maintenance Beta
- Persistent cleaner exclusions, enforced during scan and deletion.
- Local uninstall history and conservative post-uninstall residue review (exact app name only).
- Residues are review-only; personal data and registry keys are not automatically removed.

## 0.7.0
- Interactive vendor uninstaller with live status, elapsed time, exit code and registry verification.
- Fixed executable icon resource addresses and stable desktop shortcut icon.
- Windows runtime testing remains required.

## 0.7.0
- Explicit single-row selection and selection-dependent uninstall actions.
- Dark confirmation, error and result dialogs using the AimForge theme.
- Uninstall waits for the official process and preserves the installed-program list.
- Windows WPF selection smoke test in release workflow.
- Windows end-to-end testing pending.
