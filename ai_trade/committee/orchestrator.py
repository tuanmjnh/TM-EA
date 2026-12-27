"""
AI Trade Orchestrator for TM-EA.
Executes the Multi-Agent Committee Workflow:
- Full mode (default): Parallel Specialists -> Evidence Package -> Parallel 2-Round Debate -> Chair -> Hard RiskGate -> DB.
- Fast mode (`--fast-ai`): Single Chair adjudication call (~80% lower token cost) -> Hard RiskGate -> DB.
"""
import time
from concurrent.futures import ThreadPoolExecutor
from typing import Optional
from ..core.models import (MarketContext, EASignal, EvidencePackage,
                           DebateRound, CommitteeDecision, VerdictEnum)
from ..core.provider_router import ProviderRouter
from ..core.risk_gate import HardRiskGate
from .specialists import TechnicalAnalyst, NewsSentimentAnalyst, VolatilityRiskAnalyst
from .debater import BullAdvocate, BearAdvocate
from .chair import CommitteeChair
from ..storage.db import ResultsDatabase


class AIOrchestrator:
    def __init__(self,
                 providers_path: str = "config/ai/providers.json",
                 agents_path: str = "config/ai/agents.json",
                 db_path: str = "data/results.db",
                 offline_only: bool = False,
                 fast_ai: bool = False):
        self.router = ProviderRouter(providers_path, agents_path, offline_only=offline_only)
        self.risk_gate = HardRiskGate()
        self.db = ResultsDatabase(db_path)
        self.fast_ai = fast_ai

        # Initialize Committee Members
        self.tech_analyst = TechnicalAnalyst(self.router)
        self.news_analyst = NewsSentimentAnalyst(self.router)
        self.risk_analyst = VolatilityRiskAnalyst(self.router)
        self.bull_debater = BullAdvocate(self.router)
        self.bear_debater = BearAdvocate(self.router)
        self.chair = CommitteeChair(self.router)

    def evaluate_signal(self, context: MarketContext, signal: EASignal) -> CommitteeDecision:
        """Run the end-to-end multi-agent evaluation pipeline on an incoming EA signal."""
        t0 = time.time()

        if self.fast_ai:
            # Fast mode: single Chair call with full MarketContext & EASignal (~80% token savings)
            evidence = EvidencePackage(context=context, signal=signal)
            debate = DebateRound(round_number=0, bull_argument="fast-ai mode", bear_argument="fast-ai mode")
            tech_report = news_report = risk_report = None
            model_ver = "chair-fast-v1.0"
        else:
            # Step 1: Run 3 Independent Specialists in parallel
            with ThreadPoolExecutor(max_workers=3) as pool:
                f_tech = pool.submit(self.tech_analyst.analyze, context, signal)
                f_news = pool.submit(self.news_analyst.analyze, context, signal)
                f_risk = pool.submit(self.risk_analyst.analyze, context, signal)
                tech_report = f_tech.result()
                news_report = f_news.result()
                risk_report = f_risk.result()

            # Step 2: Compile Evidence Package
            evidence = EvidencePackage(
                context=context,
                signal=signal,
                technical=tech_report,
                sentiment=news_report,
                risk=risk_report
            )

            # Step 3 & 4: Round 1 & Round 2 Debate in parallel per round
            with ThreadPoolExecutor(max_workers=2) as pool:
                f_bull = pool.submit(self.bull_debater.build_argument, evidence)
                f_bear = pool.submit(self.bear_debater.build_argument, evidence)
                bull_arg = f_bull.result()
                bear_arg = f_bear.result()

            with ThreadPoolExecutor(max_workers=2) as pool:
                f_breb = pool.submit(self.bull_debater.rebuttal, evidence, bear_arg)
                f_sreb = pool.submit(self.bear_debater.rebuttal, evidence, bull_arg)
                bull_reb = f_breb.result()
                bear_reb = f_sreb.result()

            debate = DebateRound(
                round_number=2,
                bull_argument=bull_arg,
                bear_argument=bear_arg,
                bull_rebuttal=bull_reb,
                bear_rebuttal=bear_reb
            )
            model_ver = "multi-agent-v1.1-parallel"

        # Step 5: Chair Adjudication
        verdict, confidence, exec_params, chair_reason = self.chair.adjudicate(evidence, debate)

        # Step 6: Hard RiskGate Validation
        validation = self.risk_gate.validate(signal, exec_params, context)

        # If RiskGate rejected, override verdict to HOLD
        if not validation.passed:
            verdict = VerdictEnum.HOLD
            exec_params.suggested_risk_mult = 0.0

        latency_ms = (time.time() - t0) * 1000.0

        committee_summary = {
            "technical": tech_report.model_dump() if tech_report else None,
            "sentiment": news_report.model_dump() if news_report else None,
            "risk": risk_report.model_dump() if risk_report else None,
            "debate": debate.model_dump()
        }

        decision = CommitteeDecision(
            symbol=context.symbol,
            source_setup=signal.setup_name,
            verdict=verdict,
            confidence=confidence,
            execution_params=exec_params,
            chair_reasoning=chair_reason,
            committee_summary=committee_summary,
            validation=validation,
            model_version=model_ver,
            latency_ms=latency_ms
        )

        # Step 7: Record to SQLite results.db
        decision_id = self.db.record_decision(decision)
        decision.id = decision_id

        return decision
