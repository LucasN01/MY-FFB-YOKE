# subir-pdf-tesis.ps1
# Sube tesis/main.pdf a origin/master en GitHub (pedido del usuario, 2026-11-30: el PDF tiene
# que estar siempre en la carpeta tesis del repositorio, actualizado en cada compilacion).
# Lo llama compilar-tesis.ps1 -CopiarPdf; tambien se puede correr solo.
#
# Arma un commit ENCIMA DE origin/master que cambia solo tesis/main.pdf (indice temporal y
# commit-tree), y lo sube. No toca la rama actual, el directorio de trabajo ni otros archivos:
# el codigo de las ramas sigue subiendose solo a pedido. Si master local estaba igual a
# origin/master, lo avanza tambien. tesis/main.pdf sigue en .gitignore para que las ramas no lo
# versionen; en master queda versionado, de modo que integrar una rama a master ya no es un
# avance rapido sino un merge (sin conflictos: las ramas no tocan el PDF).
# Imprime una linea: OK / SIN CAMBIOS / FALLO.
# Uso: powershell -ExecutionPolicy Bypass -File herramientas/flujo/subir-pdf-tesis.ps1

$ErrorActionPreference = "Continue"
$raiz = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$ruta = 'tesis/main.pdf'
$pdf = Join-Path $raiz $ruta
if (-not (Test-Path -LiteralPath $pdf)) { Write-Output "FALLO subir PDF: no existe $ruta"; exit 1 }

function Invoke-Git { $s = & git -C $raiz @args 2>$null; if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ')" }; return $s }

$indice = Join-Path $raiz 'tmp\indice-pdf-tesis'
try {
    Invoke-Git fetch -q origin master | Out-Null
    $base = (Invoke-Git rev-parse origin/master).Trim()
    $blob = (Invoke-Git hash-object -w -- $pdf).Trim()
    $previo = & git -C $raiz rev-parse "${base}:$ruta" 2>$null
    if ($LASTEXITCODE -eq 0 -and $previo.Trim() -eq $blob) { Write-Output "SIN CAMBIOS: el $ruta de GitHub ya es el actual"; exit 0 }

    New-Item -ItemType Directory -Force (Split-Path $indice) | Out-Null
    $env:GIT_INDEX_FILE = $indice
    Invoke-Git read-tree $base | Out-Null
    Invoke-Git update-index --add --cacheinfo "100644,$blob,$ruta" | Out-Null
    $arbol = (Invoke-Git write-tree).Trim()
    Remove-Item Env:GIT_INDEX_FILE
    $fecha = Get-Date -Format 'yyyy-MM-dd HH:mm'
    $commit = ("Tesis: main.pdf compilado el $fecha" | & git -C $raiz commit-tree $arbol -p $base)
    if ($LASTEXITCODE -ne 0 -or -not $commit) { throw 'git commit-tree' }
    $commit = $commit.Trim()
    & git -C $raiz push -q origin "${commit}:refs/heads/master" 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'git push (origin/master cambio mientras tanto o no hay conexion)' }
    Invoke-Git fetch -q origin master | Out-Null

    # master local: si estaba igual a origin/master, avanzarlo; si no, avisar
    $local = (& git -C $raiz rev-parse --verify -q master 2>$null)
    $aviso = ''
    if ($local -and $local.Trim() -eq $base) {
        Invoke-Git update-ref refs/heads/master $commit $base | Out-Null
        $actual = (& git -C $raiz symbolic-ref -q --short HEAD 2>$null)
        if ($actual -eq 'master') { Invoke-Git update-index --add --cacheinfo "100644,$blob,$ruta" | Out-Null }
    } elseif ($local) {
        $aviso = ' (master local no estaba igual a origin/master: integrarlo con git merge origin/master antes de subirlo)'
    }
    Write-Output ("OK $ruta subido a GitHub (master " + $commit.Substring(0,7) + ")$aviso")
    exit 0
} catch {
    Write-Output "FALLO subir PDF: $($_.Exception.Message). El PDF quedo en $ruta, sin subir."
    exit 1
} finally {
    if (Test-Path Env:GIT_INDEX_FILE) { Remove-Item Env:GIT_INDEX_FILE }
    if (Test-Path -LiteralPath $indice) { Remove-Item -LiteralPath $indice -Force }
}
