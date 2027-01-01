param(
  [Parameter(Mandatory=$true)][string]$Name,
  [double]$Deposit=10000,
  [string]$Currency='USC',
  [double]$InitialLot=0.01,
  [bool]$AutoScaleLot=$false,
  [double]$CapitalPerMinLot=10000,
  [double]$LotMult=1.20,
  [double]$MaxLotPerOrder=0.05,
  [int]$MaxOrdersPerSide=4,
  [double]$MaxImbalanceLot=0.03,
  [int]$MinGridStepPoints=2500,
  [double]$GridATRMult=1.25,
  [int]$BETriggerPoints=1200,
  [double]$BasketTargetPct=0.10,
  [double]$PairTargetPct=0.04,
  [double]$SoftDD=8.0,
  [double]$HedgeLockDD=14.0,
  [double]$HardStopDD=20.0,
  [string]$From='2026.12.01',
  [string]$To='2026.12.17',
  [int]$Model=4,
  [string]$Sym='XAUUSDm',
  [string]$Period='M5',
  [int]$Leverage=2000
)

$exe = 'C:\Program Files\MetaTrader 5\terminal64.exe'
$termData = 'C:\Users\tuanmjnh\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075'
$common = 'C:\Users\tuanmjnh\AppData\Roaming\MetaQuotes\Terminal\Common\Files'
$csv = "$common\TM_Equilibrium_report_$Sym.csv"
$cfg = "D:\Applications\TM-EA\config\test\test_equilibrium_run.ini"
$outDir = "D:\Applications\TM-EA\reports\backtests\TM_Equilibrium"
$ex5Src = "D:\Applications\TM-EA\MQL5\Experts\TM_Equilibrium.ex5"

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $cfg) | Out-Null
Copy-Item $ex5Src "$termData\MQL5\Experts\TM\TM_Equilibrium.ex5" -Force
Copy-Item $ex5Src "$termData\MQL5\Experts\TM_Equilibrium.ex5" -Force
Remove-Item $csv -ErrorAction SilentlyContinue

$ini = @"
[Common]

[Tester]
Expert=TM\TM_Equilibrium.ex5
Symbol=$Sym
Period=$Period
Optimization=0
Model=$Model
FromDate=$From
ToDate=$To
ForwardMode=0
Deposit=$Deposit
Currency=$Currency
ProfitInPips=0
Leverage=$Leverage
ExecutionMode=0
Visual=0
ReplaceReport=1
ShutdownTerminal=1

[TesterInputs]
InpEnabled=true||false||0||true||N
InpDrainMode=false||false||0||true||N
InpMagicNumber=888001||888001||1||8880010||N
InpTradeComment=TM_EQ
InpDeviationPoints=25||25||1||100||N
InpATR_TF=5||5||0||49153||N
InpATR_Period=14||14||1||100||N
InpInitialLot=$InitialLot||$InitialLot||0.01||1.0||N
InpAutoScaleLot=$(if($AutoScaleLot){'true'}else{'false'})||false||0||true||N
InpCapitalPerMinLot=$CapitalPerMinLot||$CapitalPerMinLot||1000||100000||N
InpLotMultiplier=$LotMult||$LotMult||1.0||2.0||N
InpMaxLotPerOrder=$MaxLotPerOrder||$MaxLotPerOrder||0.01||1.0||N
InpMaxOrdersPerSide=$MaxOrdersPerSide||$MaxOrdersPerSide||1||10||N
InpMaxImbalanceLot=$MaxImbalanceLot||$MaxImbalanceLot||0.01||1.0||N
InpMinGridStepPoints=$MinGridStepPoints||$MinGridStepPoints||100||20000||N
InpGridATRMult=$GridATRMult||$GridATRMult||0.2||5.0||N
InpUseEmergencySL=false||false||0||true||N
InpEmergencySLPoints=60000||60000||1000||150000||N
InpEmergencySLAtrMult=20.0||20.0||3.0||40.0||N
InpAutoReseedEmptySide=true||false||0||true||N
InpCycleCooldownSec=10||10||0||600||N
InpReseedCooldownSec=60||60||5||600||N
InpTrimSideCooldownSec=900||900||0||7200||N
InpEnableTrendBias=true||false||0||true||N
InpTrendTF=15||15||0||49153||N
InpTrendFastEMA=21||21||5||100||N
InpTrendSlowEMA=50||50||10||200||N
InpTrendLotExtra=0.01||0.01||0.0||0.10||N
InpTrendLotMult=1.50||1.50||1.0||3.0||N
InpTrendMinGapATR=0.15||0.15||0.0||2.0||N
InpEnableAutoSL=true||false||0||true||N
InpBE_TriggerPoints=$BETriggerPoints||$BETriggerPoints||100||10000||N
InpBE_AtrMult=0.80||0.80||0.1||3.0||N
InpBE_BufferPoints=150||150||10||2000||N
InpTrail1_TriggerPts=2500||2500||500||10000||N
InpTrail1_DistPts=1200||1200||100||5000||N
InpTrail1_AtrMult=0.80||0.80||0.1||3.0||N
InpTrail2_TriggerPts=5000||5000||500||20000||N
InpTrail2_DistPts=600||600||100||5000||N
InpTrail2_AtrMult=0.40||0.40||0.1||3.0||N
InpTrailStepPoints=150||150||10||1000||N
InpUsePctTarget=true||false||0||true||N
InpBasketTargetPct=$BasketTargetPct||$BasketTargetPct||0.05||5.0||N
InpBasketTargetMoney=5.0||5.0||0.5||500.0||N
InpMinBasketMoney=5.0||5.0||0.5||500.0||N
InpEnablePairBalancing=true||false||0||true||N
InpPairTargetPct=$PairTargetPct||$PairTargetPct||0.01||2.0||N
InpMinPairMoney=2.0||2.0||0.1||500.0||N
InpMinOrdersForPair=3||3||2||10||N
InpUseCloseBy=true||false||0||true||N
InpStaleOrderHours=48||48||0||240||N
InpStaleTrimFloorMoney=-1.0||-1.0||-10.0||5.0||N
InpMaxSpreadPoints=1500||1500||10||5000||N
InpBrokerGMTOffset=0||0||-12||12||N
InpBlockRollover=true||false||0||true||N
InpRolloverStartGMT=21||21||0||23||N
InpRolloverEndGMT=23||23||0||23||N
InpMinMarginLevelPct=500.0||500.0||100.0||2000.0||N
InpSoftDD_Pct=$SoftDD||$SoftDD||1.0||25.0||N
InpHedgeLockDD_Pct=$HedgeLockDD||$HedgeLockDD||2.0||25.0||N
InpHardStopDD_Pct=$HardStopDD||$HardStopDD||5.0||50.0||N
InpMaxGlobalDD_Pct=20.0||20.0||0.0||50.0||N
InpDailyMaxLoss_Pct=0.0||0.0||0.0||25.0||N
InpHardStopCooldownHrs=24||24||1||168||N
InpShowHUD=false||false||0||true||N
"@
Set-Content -Path $cfg -Value $ini -Encoding Ascii

$sw = [Diagnostics.Stopwatch]::StartNew()
$p = Start-Process -FilePath $exe -ArgumentList "/config:`"$cfg`"" -PassThru
$p.WaitForExit(300000) | Out-Null
$sw.Stop()

$dst = "$outDir\$Name.csv"
if(Test-Path $csv){
  Copy-Item $csv $dst -Force
  "DONE $Name  seconds=$([math]::Round($sw.Elapsed.TotalSeconds,1))"
  Get-Content $dst
} else {
  "FAILED $Name - no CSV (check tester log)"
  $tlog = Get-ChildItem "$termData\Tester\logs" -Filter "*.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if($tlog){
    "Latest tester log: $($tlog.FullName)"
    Get-Content $tlog.FullName -Tail 30
  }
}
