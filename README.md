# SystemForge 0.3.0 — Windows x64

Aplicacao PowerShell 5.1 / WPF com tema AimForge Neon Arena. O EXE e um launcher Go que inclui os scripts; nao exige Go no PC do utilizador. Nao assinado digitalmente. Windows 10/11 x64 previsto. Sem instalacao de drivers automatica, sem remocao automatica de residuos de programas, sem temperaturas/GPU live.

## Executar
Abra SystemForge.exe numa pasta do utilizador onde tenha permissao de escrita. Nao e necessario administrador para o uso normal. O EXE incluido foi compilado sem repositorio associado: atualizacoes ficam desativadas ate compilar/publicar com o seu repositorio. O launcher extrai os scripts numa pasta temporaria e usa PowerShell 5.1.

## GitHub (repositorio publico)
Crie um repositorio vazio no GitHub, instale Git, autentique-se (por exemplo GitHub CLI `gh auth login`) e execute na pasta do projeto no Windows PowerShell:

```powershell
git init
git branch -M main
git remote add origin https://github.com/TEU_UTILIZADOR/SystemForge.git
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Publish.ps1 -Version 0.3.0
```

A tag inicia GitHub Actions, que valida a sintaxe PowerShell/XML, compila e publica EXE e SHA256 em Releases. Descarregue o EXE dessa release para obter o repositorio associado. Em futuras alteracoes execute Publish.ps1 com uma versao nova (ex. 0.3.1). Nao publica automaticamente cada edicao: a publicacao e explicitamente iniciada pelo autor. Nao guarda tokens no codigo. Para compilacao local instale Go e execute `Build.ps1 -Repository TEU_UTILIZADOR/SystemForge`.

## Atualizacoes
Verifica automaticamente a primeira release estavel no arranque (sem administrador), tambem em Settings. Pede confirmacao antes de instalar, descarrega via HTTPS, verifica SHA256 e substitui o EXE depois de fechar; guarda o anterior em `.previous`. Se falhar, feche a app e restaure manualmente esse ficheiro. O SHA256 da mesma release deteta corrupcao, nao protege de comprometimento do repositorio. Proteja a conta GitHub com MFA; para distribuicao profissional use assinatura Authenticode e validacao de assinatura antes de atualizar. Nao use repositorio de terceiros. O updater nao deve ser executado elevado. Repositorios privados nao sao suportados.

## Melhorias 0.3

Graficos de CPU/RAM/disco (40 amostras), reutilizacao do runspace de monitorizacao, pesquisa com debounce de 300 ms, virtualizacao de tabelas, exportacao CSV, inventario de hardware e estado de saude de discos, revisao de localizacao de instalacao. Nao existem benchmarks em Windows.

## Validacao
EXE cross-compilado em Linux, XML validado. WPF, PowerShell, instalacao de updates e workflow ainda necessitam de testes reais no Windows. Teste numa VM e faca backup antes de operacoes destrutivas. O inventario de residuos e apenas uma revisao da localizacao e chave do programa selecionado, nao uma detecao completa apos desinstalacao.
