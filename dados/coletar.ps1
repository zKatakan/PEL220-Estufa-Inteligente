param(
    [string]$Versao = "original",
    [double]$Horas = 24
)

$ErrorActionPreference = "Stop"
$url = "http://localhost:8080/api/estado"
$arquivo = "C:\pel220\experimentos\$Versao.csv"

if (Test-Path $arquivo) {
    throw "O arquivo ja existe: $arquivo"
}

$estado = Invoke-RestMethod $url
$inicio = $estado.relogio.dia * 24 + $estado.relogio.hora
$litrosIniciais = @($estado.fisica.canteiros | ForEach-Object { $_.litros })

Write-Host "Iniciando experimento: $Versao" -ForegroundColor Cyan

while ($true) {
    $e = Invoke-RestMethod $url
    $tempo = $e.relogio.dia * 24 + $e.relogio.hora
    $decorrido = $tempo - $inicio

    if ($decorrido -lt 0) {
        throw "O relogio do simulador foi reiniciado."
    }

    $a = $e.fisica.canteiros[0]
    $b = $e.fisica.canteiros[1]
    $c = $e.fisica.canteiros[2]

    $linha = [PSCustomObject]@{
        Versao = $Versao
        Dia = $e.relogio.dia
        Hora = $e.relogio.hora
        Minutos = [math]::Round($decorrido * 60, 3)
        Temperatura = $e.fisica.temperatura
        UmidadeAr = $e.fisica.umidade
        SoloA = $a.umidade_solo
        SoloB = $b.umidade_solo
        SoloC = $c.umidade_solo
        LitrosA = [math]::Round(($a.litros - $litrosIniciais[0]), 4)
        LitrosB = [math]::Round(($b.litros - $litrosIniciais[1]), 4)
        LitrosC = [math]::Round(($c.litros - $litrosIniciais[2]), 4)
        KsA = $a.estresse
        KsB = $b.estresse
        KsC = $c.estresse
        ValvulaA = $e.fisica.efeito.valvulas[0]
        ValvulaB = $e.fisica.efeito.valvulas[1]
        ValvulaC = $e.fisica.efeito.valvulas[2]
        Ventilador = $e.fisica.efeito.ventilador
        Tela = $e.fisica.efeito.tela
        Radiacao = $e.clima.rs
        TemperaturaExterna = $e.clima.t_ext
    }

    $linha | Export-Csv -Path $arquivo `
        -Append -NoTypeInformation `
        -Encoding UTF8 -UseCulture

    $progresso = [math]::Min(100, ($decorrido / $Horas) * 100)

    Write-Progress `
        -Activity "Experimento: $Versao" `
        -Status ("{0:N1} de {1} horas simuladas" -f $decorrido, $Horas) `
        -PercentComplete $progresso

    if ($decorrido -ge $Horas) {
        break
    }

    Start-Sleep -Seconds 1
}

Write-Progress -Activity "Experimento" -Completed
Write-Host "Experimento concluido!" -ForegroundColor Green
Write-Host "Arquivo salvo em: $arquivo"