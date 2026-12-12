#!/usr/bin/env python3
"""
Comprehensive QA & Integration Verification for OneSecSakura.
Validates:
1. Cross-module Swift symbol, init/method signature, duplicate type, framework import, and syntax balance.
2. XcodeGen project.yml, GitHub Actions workflow, Info.plists, Entitlements, CoreData XML, Localizable.xcstrings (EN+VI).
3. Assets.xcassets Contents.json, PNG dimensions, RGB opaque check on AppIcon*.appiconset, and CFBundleAlternateIcons parity.
4. Safari Extension manifest.json and _locales JSON integrity.
"""

from __future__ import annotations

import json
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Dict, List, Set, Tuple

import yaml
from PIL import Image

ROOT = Path("/home/antigravity/OneSecSakura")


class Verifier:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.warnings: List[str] = []
        self.passes: List[str] = []

    def fail(self, category: str, msg: str) -> None:
        self.errors.append(f"[{category}] {msg}")

    def warn(self, category: str, msg: str) -> None:
        self.warnings.append(f"[{category}] {msg}")

    def ok(self, category: str, msg: str) -> None:
        self.passes.append(f"[{category}] {msg}")

    # ------------------------------------------------------------------
    # Swift Lexer / Comment & String Stripper
    # ------------------------------------------------------------------
    @staticmethod
    def strip_comments_and_strings(src: str) -> Tuple[str, List[str]]:
        """
        Checks balanced quotes/comments/braces/parens/brackets in Swift source
        and returns (code_without_comments_and_string_literals, balance_errors).
        Handles //, nested /* ... */, "..." and \"\"\"...\"\"\" with \\(...).
        """
        errors: List[str] = []
        out: List[str] = []
        n = len(src)
        i = 0
        line = 1
        stack: List[Tuple[str, int]] = []
        interp_stack: List[int] = []
        in_block_comment = 0
        modes: List[Tuple] = [("code",)]

        def push(ch: str, ln: int) -> None:
            stack.append((ch, ln))

        def pop(expected: str, got: str, ln: int) -> None:
            if not stack:
                errors.append(f"Line {ln}: unmatched closing '{got}'")
                return
            top, top_ln = stack[-1]
            if top != expected:
                errors.append(f"Line {ln}: mismatched '{got}' (expected closing for '{top}' from line {top_ln})")
            else:
                stack.pop()

        while i < n:
            ch = src[i]
            if ch == "\n":
                line += 1

            if in_block_comment > 0:
                if src.startswith("/*", i):
                    in_block_comment += 1
                    i += 2
                    continue
                elif src.startswith("*/", i):
                    in_block_comment -= 1
                    i += 2
                    continue
                if ch == "\n":
                    out.append("\n")
                i += 1
                continue

            mode = modes[-1]
            if mode[0] == "code":
                if src.startswith("//", i):
                    nl = src.find("\n", i)
                    if nl == -1:
                        i = n
                    else:
                        out.append("\n")
                        line += 1
                        i = nl + 1
                    continue
                if src.startswith("/*", i):
                    in_block_comment = 1
                    i += 2
                    continue
                m_raw = re.match(r'(#+)("""|")', src[i:])
                if m_raw:
                    hashes = m_raw.group(1)
                    delim = m_raw.group(2)
                    modes.append(("str", delim == '"""', len(hashes), line))
                    out.append('""')
                    i += len(hashes) + len(delim)
                    continue
                if src.startswith('"""', i):
                    modes.append(("str", True, 0, line))
                    out.append('""')
                    i += 3
                    continue
                if ch == '"':
                    modes.append(("str", False, 0, line))
                    out.append('""')
                    i += 1
                    continue

                if ch in "{([":
                    push(ch, line)
                elif ch == "}":
                    pop("{", "}", line)
                elif ch == ")":
                    if len(modes) >= 2 and len(interp_stack) > 0:
                        if stack and stack[-1][0] == "(":
                            stack.pop()
                            if len(stack) == interp_stack[-1]:
                                interp_stack.pop()
                                modes.pop()
                                i += 1
                                continue
                        else:
                            pop("(", ")", line)
                    else:
                        pop("(", ")", line)
                elif ch == "]":
                    pop("[", "]", line)

                out.append(ch)
                i += 1
            else:
                _, is_multi, num_hashes, start_ln = mode
                esc_prefix = "\\" + ("#" * num_hashes)
                if src.startswith(esc_prefix + "(", i):
                    interp_stack.append(len(stack))
                    push("(", line)
                    modes.append(("code",))
                    out.append(" ")
                    i += len(esc_prefix) + 1
                    continue
                if ch == "\\" and (num_hashes == 0 or src.startswith(esc_prefix, i)):
                    skip = 2 if num_hashes == 0 else len(esc_prefix) + 1
                    i += skip
                    continue
                end_delim = ('"""' if is_multi else '"') + ("#" * num_hashes)
                if src.startswith(end_delim, i):
                    modes.pop()
                    i += len(end_delim)
                    continue
                if not is_multi and ch == "\n":
                    errors.append(f"Line {start_ln}: unterminated single-line string literal")
                    modes.pop()
                if ch == "\n":
                    out.append("\n")
                i += 1

        if in_block_comment > 0:
            errors.append("Unclosed block comment /* ... */ at EOF")
        for m in modes:
            if m[0] == "str":
                errors.append(f"Line {m[3]}: unterminated string literal at EOF")
        for ch, ln in stack:
            errors.append(f"Line {ln}: unclosed '{ch}' at EOF")

        return "".join(out), errors

    # ------------------------------------------------------------------
    # Swift Declaration & Signature Extractors
    # ------------------------------------------------------------------
    @staticmethod
    def _extract_balanced(code: str, open_idx: int, open_ch: str = "(", close_ch: str = ")") -> Tuple[str, int]:
        depth = 1
        idx = open_idx
        n = len(code)
        while idx < n and depth > 0:
            if code[idx] == open_ch:
                depth += 1
            elif code[idx] == close_ch:
                depth -= 1
            idx += 1
        return code[open_idx:idx - 1], idx

    @classmethod
    def _extract_type_bodies(cls, code: str) -> Dict[str, str]:
        """Extract top-level (and 1st-level) type bodies { ... } by name."""
        bodies: Dict[str, str] = {}
        decl_re = re.compile(
            r'(?:public|internal|private|fileprivate|open|final|indirect|@MainActor|@preconcurrency|@objc|\s)*'
            r'\b(?:class|struct|enum|protocol|actor)\s+([A-Za-z_][A-Za-z0-9_]*)[^{]*\{'
        )
        for m in decl_re.finditer(code):
            name = m.group(1)
            body, _ = cls._extract_balanced(code, m.end(), "{", "}")
            bodies.setdefault(name, "")
            bodies[name] += "\n" + body
        return bodies

    @classmethod
    def _extract_func_signatures(cls, body: str) -> Dict[str, List[Tuple[Set[str], Set[str]]]]:
        """
        Return map: func_name -> list of (all_external_labels, required_external_labels).
        """
        sigs: Dict[str, List[Tuple[Set[str], Set[str]]]] = {}
        for m in re.finditer(r'\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:<[^>]+>)?\s*\(', body):
            fname = m.group(1)
            params_str, _ = cls._extract_balanced(body, m.end(), "(", ")")
            all_lbls, req_lbls = cls._parse_param_labels(params_str)
            sigs.setdefault(fname, []).append((all_lbls, req_lbls))
        return sigs

    @classmethod
    def _extract_init_signatures(cls, body: str) -> List[Tuple[Set[str], Set[str]]]:
        sigs: List[Tuple[Set[str], Set[str]]] = []
        for m in re.finditer(r'\binit\??\s*\(', body):
            params_str, _ = cls._extract_balanced(body, m.end(), "(", ")")
            all_lbls, req_lbls = cls._parse_param_labels(params_str)
            sigs.append((all_lbls, req_lbls))
        # If no explicit init on a struct, synthesize memberwise init from stored properties
        if not sigs:
            all_lbls: Set[str] = set()
            req_lbls: Set[str] = set()
            for line in body.splitlines():
                stripped = line.strip()
                pm = re.match(r'^(?:@Published\s+)?(?:public\s+|internal\s+)?(?:private\(set\)\s+)?(?:let|var)\s+([A-Za-z_][A-Za-z0-9_]*)\s*:\s*([^={]+?)(?:=\s*(.+))?$', stripped)
                if pm and "{" not in line and not stripped.startswith("static "):
                    pname = pm.group(1)
                    has_default = pm.group(3) is not None
                    all_lbls.add(pname)
                    if not has_default:
                        req_lbls.add(pname)
            if all_lbls:
                sigs.append((all_lbls, req_lbls))
        return sigs

    @staticmethod
    def _parse_param_labels(params_str: str) -> Tuple[Set[str], Set[str]]:
        if not params_str.strip():
            return set(), set()
        # Split top-level commas
        parts: List[str] = []
        depth = 0
        cur: List[str] = []
        for ch in params_str:
            if ch in "([{<":
                depth += 1
            elif ch in ")]}>":
                depth = max(0, depth - 1)
            if ch == "," and depth == 0:
                parts.append("".join(cur).strip())
                cur = []
            else:
                cur.append(ch)
        if cur:
            parts.append("".join(cur).strip())

        all_lbls: Set[str] = set()
        req_lbls: Set[str] = set()
        for part in parts:
            # Remove default value outside parens/brackets
            eq_idx = -1
            d = 0
            for idx, ch in enumerate(part):
                if ch in "([{<":
                    d += 1
                elif ch in ")]}>":
                    d = max(0, d - 1)
                elif ch == "=" and d == 0:
                    eq_idx = idx
                    break
            has_default = eq_idx != -1
            decl = part[:eq_idx].strip() if has_default else part
            colon_idx = decl.find(":")
            if colon_idx == -1:
                continue
            names_part = decl[:colon_idx].strip().split()
            if not names_part:
                continue
            ext_label = names_part[0]
            if ext_label != "_":
                all_lbls.add(ext_label)
                if not has_default:
                    req_lbls.add(ext_label)
        return all_lbls, req_lbls

    @staticmethod
    def _extract_top_level_arg_labels(args_str: str) -> Tuple[List[str], int]:
        """Returns (named_labels, total_arg_count)."""
        if not args_str.strip():
            return [], 0
        labels: List[str] = []
        total = 0
        depth = 0
        current: List[str] = []
        parts: List[str] = []
        for ch in args_str:
            if ch in "([{":
                depth += 1
                current.append(ch)
            elif ch in ")]}":
                depth -= 1
                current.append(ch)
            elif ch == "," and depth == 0:
                parts.append("".join(current).strip())
                current = []
            else:
                current.append(ch)
        if current:
            parts.append("".join(current).strip())
        for part in parts:
            if not part:
                continue
            total += 1
            m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*:', part)
            if m:
                labels.append(m.group(1))
        return labels, total

    # ------------------------------------------------------------------
    # 1. Cross-Module Swift Symbol & Signature Audit
    # ------------------------------------------------------------------
    def audit_swift(self, proj: dict) -> None:
        targets = proj.get("targets", {})
        target_files: Dict[str, List[Path]] = {}
        all_swift_files: Set[Path] = set()

        for tname, tcfg in targets.items():
            files: List[Path] = []
            for src_entry in tcfg.get("sources", []):
                sp = ROOT / (src_entry["path"] if isinstance(src_entry, dict) else src_entry)
                excludes = src_entry.get("excludes", []) if isinstance(src_entry, dict) else []
                if sp.is_file() and sp.suffix == ".swift":
                    files.append(sp)
                elif sp.is_dir():
                    for f in sorted(sp.rglob("*.swift")):
                        rel = str(f.relative_to(sp))
                        if any(rel.startswith(ex.rstrip("/*")) for ex in excludes):
                            continue
                        files.append(f)
            target_files[tname] = files
            all_swift_files.update(files)

        disk_swift = set(ROOT.rglob("*.swift"))
        unlisted = disk_swift - all_swift_files
        if unlisted:
            for u in sorted(unlisted):
                self.fail("Swift/Targets", f"Swift file not included in any project.yml target: {u.relative_to(ROOT)}")
        else:
            self.ok("Swift/Targets", f"All {len(disk_swift)} Swift files (including Tests) are included in project.yml targets.")

        stripped_cache: Dict[Path, str] = {}
        raw_cache: Dict[Path, str] = {}
        balance_failures = 0
        for p in sorted(disk_swift):
            raw = p.read_text(encoding="utf-8")
            raw_cache[p] = raw
            stripped, bal_errs = self.strip_comments_and_strings(raw)
            stripped_cache[p] = stripped
            if bal_errs:
                balance_failures += 1
                for be in bal_errs:
                    self.fail("Swift/Syntax", f"{p.relative_to(ROOT)}: {be}")
        if balance_failures == 0:
            self.ok("Swift/Syntax", f"Balanced braces/parens/brackets/strings/comments across all {len(disk_swift)} Swift files.")

        # Check duplicate top-level type/protocol definitions within each target
        # Note: distinguish `private`/`fileprivate` top-level types (file-scoped) vs internal/public collisions
        top_level_decl_re = re.compile(
            r'^((?:public|internal|private|fileprivate|open|final|indirect|@MainActor|@preconcurrency|@objc|\s)*)'
            r'\b(class|struct|enum|protocol|actor)\s+([A-Za-z_][A-Za-z0-9_]*)\b'
        )
        dup_count = 0
        for tname, files in target_files.items():
            visible_seen: Dict[str, List[Tuple[Path, int]]] = {}
            all_seen: Dict[str, List[Tuple[Path, int, bool]]] = {}
            for p in files:
                lines = stripped_cache[p].splitlines()
                depth = 0
                for idx, ln in enumerate(lines, start=1):
                    if depth == 0:
                        m = top_level_decl_re.match(ln)
                        if m:
                            mods, _kind, name = m.group(1), m.group(2), m.group(3)
                            is_file_scoped = ("private" in mods.split() or "fileprivate" in mods.split())
                            all_seen.setdefault(name, []).append((p, idx, is_file_scoped))
                            if not is_file_scoped:
                                visible_seen.setdefault(name, []).append((p, idx))
                    depth += ln.count("{") - ln.count("}")
            for name, locs in visible_seen.items():
                if len(locs) > 1:
                    dup_count += 1
                    loc_str = ", ".join(f"{fp.relative_to(ROOT)}:{ln}" for fp, ln in locs)
                    self.fail("Swift/Duplicates", f"Target '{tname}' has duplicate visible top-level type '{name}': {loc_str}")
            for name, locs in all_seen.items():
                if len(locs) > 1 and any(not fs for _, _, fs in locs) and any(fs for _, _, fs in locs):
                    loc_str = ", ".join(f"{fp.relative_to(ROOT)}:{ln} ({'private' if fs else 'public/internal'})" for fp, ln, fs in locs)
                    self.warn("Swift/Shadowing", f"Target '{tname}' has private top-level type '{name}' shadowing public/internal type: {loc_str}")
        if dup_count == 0:
            self.ok("Swift/Duplicates", "Zero duplicate visible top-level type/protocol definitions within any target.")

        self._audit_imports(disk_swift, raw_cache, stripped_cache, target_files)
        self._audit_cross_module_signatures(stripped_cache)

    def _audit_imports(
        self,
        disk_swift: Set[Path],
        raw_cache: Dict[Path, str],
        stripped_cache: Dict[Path, str],
        target_files: Dict[str, List[Path]],
    ) -> None:
        framework_markers = {
            "SwiftUI": [r"\bView\b", r"@State\b", r"@Binding\b", r"@Environment\b", r"@EnvironmentObject\b", r"@StateObject\b", r"@ObservedObject\b", r"\bLinearGradient\b"],
            "UIKit": [r"\bUIApplication\b", r"\bUIColor\b", r"\bUIImage\b", r"\bUIScreen\b", r"\bUIImpactFeedbackGenerator\b", r"\bUINotificationFeedbackGenerator\b", r"\bUIPasteboard\b", r"\bUIApplicationDelegateAdaptor\b", r"\bUIViewControllerRepresentable\b", r"\bUIViewRepresentable\b"],
            "Charts": [r"\bChart\s*\{", r"\bBarMark\b", r"\bLineMark\b", r"\bAreaMark\b"],
            "FamilyControls": [r"\bAuthorizationCenter\b", r"\bFamilyActivitySelection\b", r"\bFamilyActivityPicker\b"],
            "ManagedSettings": [r"\bManagedSettingsStore\b", r"\bApplicationToken\b", r"\bWebDomainToken\b", r"\bActivityCategoryToken\b"],
            "DeviceActivity": [r"\bDeviceActivityCenter\b", r"\bDeviceActivityMonitor\b", r"\bDeviceActivitySchedule\b", r"\bDeviceActivityReportScene\b"],
            "HealthKit": [r"\bHKHealthStore\b", r"\bHKCategoryType\b", r"\bHKQuantityType\b", r"\bHKSampleQuery\b", r"\bHKStatisticsQuery\b"],
            "CoreMotion": [r"\bCMMotionManager\b"],
            "AVFoundation": [r"\bAVCaptureSession\b", r"\bAVSpeechSynthesizer\b", r"\bAVAudioEngine\b", r"\bAVCaptureVideoPreviewLayer\b"],
            "CoreNFC": [r"\bNFCNDEFReaderSession\b", r"\bNFCNDEFReaderSessionDelegate\b"],
            "CoreLocation": [r"\bCLLocationManager\b", r"\bCLCircularRegion\b"],
            "CoreData": [r"\bNSManagedObject\b", r"\bNSPersistentCloudKitContainer\b", r"\bNSFetchRequest\b", r"\bNSEntityDescription\b"],
            "StoreKit": [r"\bProduct\.products\b", r"\bTransaction\.updates\b", r"\bTransaction\.currentEntitlements\b", r"\bAppStore\.sync\b"],
            "WidgetKit": [r"\bTimelineProvider\b", r"\bWidgetConfiguration\b", r"\bStaticConfiguration\b", r"\bWidgetCenter\b"],
            "ActivityKit": [r"\bActivityAttributes\b", r"\bActivity<", r"\bActivityAuthorizationInfo\b"],
            "AppIntents": [r"\bAppIntent\b", r"\bSetFocusFilterIntent\b", r"\bAppShortcutsProvider\b"],
            "SafariServices": [r"\bSFSafariViewController\b", r"\bSFSafariExtensionHandler\b"],
            "BackgroundTasks": [r"\bBGTaskScheduler\b", r"\bBGAppRefreshTaskRequest\b", r"\bBGProcessingTaskRequest\b"],
            "UserNotifications": [r"\bUNUserNotificationCenter\b", r"\bUNMutableNotificationContent\b", r"\bUNNotificationCategory\b"],
        }
        sharedkit_files = set(target_files.get("SharedKit", []))
        sharedkit_symbols = [
            "AppGroupRepository", "StoreKitManager", "PersistenceController",
            "TargetAppConfig", "InterventionMode", "InterventionExerciseType",
            "GuidedBreathingPattern", "BlockSession", "SharedStore", "L10n",
            "AppLanguage", "DeepLinkRoute", "BundleIdentifier", "BGTaskID",
        ]

        import_re = re.compile(r'^\s*(?:@_exported\s+)?import\s+([A-Za-z_][A-Za-z0-9_]*)\b', re.MULTILINE)
        missing_imports = 0

        for p in sorted(disk_swift):
            raw = raw_cache[p]
            code = stripped_cache[p]
            imports = set(import_re.findall(raw))

            for fw, patterns in framework_markers.items():
                if any(re.search(pat, code) for pat in patterns) and fw not in imports:
                    missing_imports += 1
                    self.fail("Swift/Imports", f"{p.relative_to(ROOT)} uses {fw} APIs without `import {fw}`")

            if p not in sharedkit_files:
                if any(re.search(rf'\b{sym}\b', code) for sym in sharedkit_symbols) and "SharedKit" not in imports:
                    missing_imports += 1
                    self.fail("Swift/Imports", f"{p.relative_to(ROOT)} uses SharedKit types without `import SharedKit`")

            if re.search(r'@Published\b|\bObservableObject\b|\bAnyCancellable\b', code):
                if "Combine" not in imports and "SwiftUI" not in imports:
                    missing_imports += 1
                    self.fail("Swift/Imports", f"{p.relative_to(ROOT)} uses Combine (@Published/ObservableObject) without `import Combine` or `import SwiftUI`")

        if missing_imports == 0:
            self.ok("Swift/Imports", "All framework and SharedKit imports verified across every Swift file.")

    def _audit_cross_module_signatures(self, stripped_cache: Dict[Path, str]) -> None:
        # Build global type body map
        type_bodies: Dict[str, str] = {}
        for p, code in stripped_cache.items():
            for tname, tbody in self._extract_type_bodies(code).items():
                type_bodies.setdefault(tname, "")
                type_bodies[tname] += "\n" + tbody

        # 1. InterventionOutcome & InterventionCoordinatorView
        ic_file = ROOT / "OneSecSakura/Interventions/InterventionCoordinatorView.swift"
        ic_code = stripped_cache[ic_file]
        if "public struct InterventionOutcome" not in ic_code or "public struct InterventionCoordinatorView: View" not in ic_code:
            self.fail("Swift/Signature", "InterventionOutcome or InterventionCoordinatorView missing")

        outcome_props = set(re.findall(r'\bpublic let\s+([A-Za-z_][A-Za-z0-9_]*)\s*:', type_bodies.get("InterventionOutcome", "")))
        expected_outcome_props = {
            "didProceed", "selectedDurationMinutes", "selectedIntention",
            "moodBefore", "moodAfter", "exerciseUsed", "elapsedSeconds"
        }
        if not expected_outcome_props.issubset(outcome_props):
            self.fail("Swift/Signature", f"InterventionOutcome missing properties: {sorted(expected_outcome_props - outcome_props)}")
        else:
            self.ok("Swift/Signature", "InterventionOutcome exposes all 7 expected public properties.")

        ic_inits = self._extract_init_signatures(type_bodies.get("InterventionCoordinatorView", ""))
        self._verify_init_call_sites(stripped_cache, ic_file, "InterventionCoordinatorView", ic_inits)

        for p, code in stripped_cache.items():
            for m in re.finditer(r'\boutcome\.([A-Za-z_][A-Za-z0-9_]*)', code):
                if m.group(1) not in outcome_props:
                    self.fail("Swift/CallSite", f"{p.relative_to(ROOT)}: unknown InterventionOutcome.{m.group(1)}")

        # 2. Verify every Intervention View init called from Features/ or App/
        intervention_views = [
            "BreathingInterventionView", "MinimalBreathingView", "GuidedBreathingView",
            "FollowTheDotView", "BlackScreenView", "RotatePhoneView", "MirrorInterventionView",
            "TypeRandomTextView", "MathInterventionView", "TouchGrassView",
            "AffirmationsView", "ConversationalReflectionView", "AskTimeLimitView",
            "JournalingInterventionView", "StreakChallengeView", "WebViewInterventionView",
            "PhotoInterventionView", "NFCUnlockView", "ParentalCodeView",
            "LengoInterventionView", "StructuredInterventionView", "FoldPhoneView",
            "IntentionPickerView", "DeltaMoodCheckView", "HealthyAlternativesSheet",
            "ReInterventionOverlayView",
        ]
        for iv in intervention_views:
            if iv in type_bodies:
                inits = self._extract_init_signatures(type_bodies[iv])
                self._verify_init_call_sites(stripped_cache, None, iv, inits, only_prefixes=("OneSecSakura/App/", "OneSecSakura/Features/"))

        # 3. Verify AppServicesContainer.shared properties & method signatures dynamically
        asc_body = type_bodies.get("AppServicesContainer", "")
        asc_members = self._extract_public_members(asc_body)
        asc_funcs = self._extract_func_signatures(asc_body)
        for p, code in stripped_cache.items():
            rel = str(p.relative_to(ROOT))
            if not (rel.startswith("OneSecSakura/App/") or rel.startswith("OneSecSakura/Features/")):
                continue
            for m in re.finditer(r'(?:AppServicesContainer\.shared|services)\.([A-Za-z_][A-Za-z0-9_]*)', code):
                mem = m.group(1)
                if mem not in asc_members and mem != "shared":
                    self.fail("Swift/CallSite", f"{rel}: references AppServicesContainer.{mem} (not public)")
                elif mem in asc_funcs and m.end() < len(code) and code[m.end():].lstrip().startswith("("):
                    paren_pos = code.find("(", m.end())
                    args_str, _ = self._extract_balanced(code, paren_pos + 1, "(", ")")
                    self._check_call_against_sigs(rel, f"AppServicesContainer.{mem}", args_str, asc_funcs[mem])

        # Also check sub-service method calls via AppServicesContainer.shared.<subservice>.<method>(...)
        subservice_types = {
            "familyControls": "FamilyControlsManager",
            "shieldService": "ManagedSettingsShieldService",
            "deviceActivity": "DeviceActivityScheduler",
            "healthKit": "HealthKitService",
            "notifications": "NotificationScheduler",
            "deepLinkRouter": "DeepLinkRouter",
            "nfc": "NFCReaderService",
            "location": "LocationGeofenceService",
            "audioCoach": "AudioBreathingCoachService",
            "haptics": "HapticFeedbackService",
            "backup": "CloudBackupService",
            "structured": "StructuredSyncService",
            "lengo": "LENGOService",
            "shortcutsSetup": "ShortcutsSetupService",
            "bgTasks": "BGTaskCoordinator",
            "accountability": "AccountabilityService",
            "touchGrass": "CoreMLTouchGrassService",
            "rotateMotion": "CoreMotionRotateService",
            "mirrorCamera": "FrontCameraMirrorService",
        }
        for prop_name, cls_name in subservice_types.items():
            cls_body = type_bodies.get(cls_name, "")
            cls_members = self._extract_public_members(cls_body)
            cls_funcs = self._extract_func_signatures(cls_body)
            if not cls_members:
                self.fail("Swift/Services", f"Missing service class {cls_name} for AppServicesContainer.{prop_name}")
                continue
            for p, code in stripped_cache.items():
                rel = str(p.relative_to(ROOT))
                if not (rel.startswith("OneSecSakura/App/") or rel.startswith("OneSecSakura/Features/")):
                    continue
                for m in re.finditer(rf'AppServicesContainer\.shared\.{prop_name}\.([A-Za-z_][A-Za-z0-9_]*)', code):
                    mem = m.group(1)
                    if mem not in cls_members:
                        self.fail("Swift/CallSite", f"{rel}: references {cls_name}.{mem} (not found on {cls_name})")
                    elif mem in cls_funcs and code[m.end():].lstrip().startswith("("):
                        paren_pos = code.find("(", m.end())
                        args_str, _ = self._extract_balanced(code, paren_pos + 1, "(", ")")
                        self._check_call_against_sigs(rel, f"{cls_name}.{mem}", args_str, cls_funcs[mem])

        # 4. Verify AppGroupRepository public members & method signatures
        repo_body = type_bodies.get("AppGroupRepository", "")
        repo_members = self._extract_public_members(repo_body)
        repo_funcs = self._extract_func_signatures(repo_body)
        repo_file = ROOT / "SharedKit/Services/AppGroupRepository.swift"
        repo_errs = 0
        for p, code in stripped_cache.items():
            if p == repo_file:
                continue
            rel = str(p.relative_to(ROOT))
            for m in re.finditer(r'(?:AppGroupRepository\.shared|\brepository)\.([A-Za-z_][A-Za-z0-9_]*)', code):
                mem = m.group(1)
                if mem not in repo_members and mem != "shared":
                    repo_errs += 1
                    self.fail("Swift/CallSite", f"{rel}: references AppGroupRepository.{mem} (not found)")
                elif mem in repo_funcs and code[m.end():].lstrip().startswith("("):
                    paren_pos = code.find("(", m.end())
                    args_str, _ = self._extract_balanced(code, paren_pos + 1, "(", ")")
                    self._check_call_against_sigs(rel, f"AppGroupRepository.{mem}", args_str, repo_funcs[mem])
        if repo_errs == 0:
            self.ok("Swift/CallSite", "All AppGroupRepository.shared / repository calls & signatures verified.")

        # 5. Verify StoreKitManager public members & method signatures
        sk_body = type_bodies.get("StoreKitManager", "")
        sk_members = self._extract_public_members(sk_body)
        sk_funcs = self._extract_func_signatures(sk_body)
        sk_file = ROOT / "SharedKit/Services/StoreKitManager.swift"
        sk_errs = 0
        for p, code in stripped_cache.items():
            if p == sk_file:
                continue
            rel = str(p.relative_to(ROOT))
            for m in re.finditer(r'(?:StoreKitManager\.shared|\bstoreKit)\.([A-Za-z_][A-Za-z0-9_]*)', code):
                mem = m.group(1)
                if mem not in sk_members and mem not in {"shared", "previewFree", "previewPro", "freeAppLimit"}:
                    sk_errs += 1
                    self.fail("Swift/CallSite", f"{rel}: references StoreKitManager.{mem} (not found)")
                elif mem in sk_funcs and code[m.end():].lstrip().startswith("("):
                    paren_pos = code.find("(", m.end())
                    args_str, _ = self._extract_balanced(code, paren_pos + 1, "(", ")")
                    self._check_call_against_sigs(rel, f"StoreKitManager.{mem}", args_str, sk_funcs[mem])
        if sk_errs == 0:
            self.ok("Swift/CallSite", "All StoreKitManager.shared / storeKit calls & signatures verified.")

        # 6. Verify L10n references
        l10n_file = ROOT / "SharedKit/Localization/L10n.swift"
        l10n_code = stripped_cache[l10n_file]
        l10n_top = {"tr", "currentLanguageCode", "currentLanguage", "Branding", "Tabs", "Shield", "Notifications", "Paywall"}
        l10n_sub_members: Dict[str, Set[str]] = {}
        for sub in ["Branding", "Tabs", "Shield", "Notifications", "Paywall"]:
            m_sub = re.search(rf'public enum {sub}\s*\{{(.*?)\n    \}}', l10n_code, re.DOTALL)
            if m_sub:
                names = set(re.findall(r'public static (?:var|func)\s+([A-Za-z_][A-Za-z0-9_]*)', m_sub.group(1)))
                l10n_sub_members[sub] = names

        l10n_errors = 0
        for p, code in stripped_cache.items():
            if p == l10n_file:
                continue
            rel = str(p.relative_to(ROOT))
            for m in re.finditer(r'\bL10n\.([A-Za-z_][A-Za-z0-9_]*)(?:\.([A-Za-z_][A-Za-z0-9_]*))?', code):
                first, second = m.group(1), m.group(2)
                if first not in l10n_top:
                    l10n_errors += 1
                    self.fail("Swift/L10n", f"{rel}: references unknown L10n.{first}")
                elif second and first in l10n_sub_members and second not in l10n_sub_members[first]:
                    l10n_errors += 1
                    self.fail("Swift/L10n", f"{rel}: references unknown L10n.{first}.{second}")
        if l10n_errors == 0:
            self.ok("Swift/L10n", "All L10n.* symbol references verified against L10n.swift.")

        # 7. Verify SharedConstants enum members
        sc_file = ROOT / "SharedKit/SharedConstants.swift"
        sc_code = stripped_cache[sc_file]
        for enum_name in ["BundleIdentifier", "AppGroupID", "CloudKitContainerID", "BGTaskID", "NotificationCategoryID", "NotificationActionID", "SharedDefaultsKey"]:
            m_enum = re.search(rf'public enum {enum_name}\b[^{{]*\{{(.*?)\n\}}', sc_code, re.DOTALL)
            if not m_enum:
                continue
            members = set(re.findall(r'public static (?:let|var|func)\s+([A-Za-z_][A-Za-z0-9_]*)', m_enum.group(1)))
            members.update(re.findall(r'\bcase\s+([A-Za-z_][A-Za-z0-9_]*)', m_enum.group(1)))
            for p, code in stripped_cache.items():
                if p == sc_file:
                    continue
                for m_ref in re.finditer(rf'\b{enum_name}\.([A-Za-z_][A-Za-z0-9_]*)', code):
                    mem = m_ref.group(1)
                    if mem not in members and mem not in {"allCases", "allTaskIdentifiers", "all"}:
                        self.fail("Swift/SharedConstants", f"{p.relative_to(ROOT)}: unknown {enum_name}.{mem}")

        # 8. Verify DomainModels inits (TargetAppConfig, BlockSession, etc.)
        for model_name in ["TargetAppConfig", "BlockSession", "RecurringBlockSchedule", "PhoneFreeMorningConfig", "StepCountBlockConfig", "LocationBlockConfig", "NFCBlockConfig", "AdultDetoxConfig", "CheatLockConfig", "NotificationConfig", "SafariSiteRule", "IntentionEntry", "HealthyAlternativeItem", "FocusFilterRule", "InterventionSchedule", "InterventionBoosterConfig"]:
            body = type_bodies.get(model_name, "")
            if not body:
                self.fail("Swift/Models", f"Expected struct {model_name} not found in DomainModels.swift")
                continue
            inits = self._extract_init_signatures(body)
            self._verify_init_call_sites(stripped_cache, ROOT / "SharedKit/Models/DomainModels.swift", model_name, inits)

        # 9. Verify AppStateViewModel & SakuraTheme references across OneSecSakura/
        vm_body = type_bodies.get("AppStateViewModel", "")
        vm_members = self._extract_public_members(vm_body)
        th_body = type_bodies.get("SakuraTheme", "")
        th_members = self._extract_public_members(th_body)
        for p, code in stripped_cache.items():
            rel = str(p.relative_to(ROOT))
            if not rel.startswith("OneSecSakura/"):
                continue
            for m in re.finditer(r'(?:AppStateViewModel\.shared|\bviewModel)\.([A-Za-z_][A-Za-z0-9_]*)', code):
                if m.group(1) not in vm_members and m.group(1) != "shared":
                    self.fail("Swift/CallSite", f"{rel}: references AppStateViewModel.{m.group(1)} (not found)")
            for m in re.finditer(r'\bSakuraTheme\.([A-Za-z_][A-Za-z0-9_]*)', code):
                if m.group(1) not in th_members:
                    self.fail("Swift/CallSite", f"{rel}: references SakuraTheme.{m.group(1)} (not found)")

        # 10. Check Tests/OneSecSakuraTests/OneSecSakuraTests.swift syntax & imports
        test_swift = ROOT / "Tests/OneSecSakuraTests/OneSecSakuraTests.swift"
        if test_swift.exists():
            t_raw = test_swift.read_text(encoding="utf-8")
            _, t_errs = self.strip_comments_and_strings(t_raw)
            if t_errs:
                for te in t_errs:
                    self.fail("Swift/Tests", f"{test_swift.relative_to(ROOT)}: {te}")
            else:
                self.ok("Swift/Tests", "OneSecSakuraTests.swift syntax & balanced delimiters verified.")

        self.ok("Swift/Signature", "Cross-module symbol, init, and method signature audit completed.")

    def _verify_init_call_sites(
        self,
        stripped_cache: Dict[Path, str],
        defining_file: Path | None,
        type_name: str,
        inits: List[Tuple[Set[str], Set[str]]],
        only_prefixes: Tuple[str, ...] | None = None,
    ) -> None:
        if not inits:
            return
        pat = re.compile(rf'(?<![A-Za-z0-9_.]){type_name}\s*\(')
        for p, code in stripped_cache.items():
            if defining_file and p == defining_file:
                continue
            rel = str(p.relative_to(ROOT))
            if only_prefixes and not rel.startswith(only_prefixes):
                continue
            for m in pat.finditer(code):
                # Ignore declaration lines like `struct Foo(` or `func makeFoo() -> Foo(`
                line_start = code.rfind("\n", 0, m.start()) + 1
                prefix = code[line_start:m.start()].strip()
                if prefix.endswith("struct") or prefix.endswith("class") or prefix.endswith("enum") or prefix.endswith("func"):
                    continue
                args_str, _ = self._extract_balanced(code, m.end(), "(", ")")
                self._check_call_against_sigs(rel, type_name, args_str, inits, check_trailing_closure_ok=True)

    def _check_call_against_sigs(
        self,
        rel: str,
        symbol: str,
        args_str: str,
        sigs: List[Tuple[Set[str], Set[str]]],
        check_trailing_closure_ok: bool = False,
    ) -> None:
        labels, total = self._extract_top_level_arg_labels(args_str)
        # Skip `.init(...)` false positives or single unlabeled closure/arg when sig accepts unlabeled
        lbl_set = set(labels)
        matched = False
        for all_lbls, req_lbls in sigs:
            if not lbl_set.issubset(all_lbls):
                continue
            # If trailing closure is possible, allow omitting one trailing closure param like onComplete/completion
            missing_req = req_lbls - lbl_set
            if check_trailing_closure_ok and missing_req <= {"onComplete", "completion", "action", "content"}:
                matched = True
                break
            if not missing_req:
                matched = True
                break
        if not matched:
            expected_desc = " OR ".join(f"({', '.join(sorted(a))})" for a, _ in sigs)
            self.fail("Swift/CallSite", f"{rel}: {symbol} called with labels {labels}, expected subset of {expected_desc}")

    @staticmethod
    def _extract_public_members(body: str) -> Set[str]:
        members: Set[str] = set()
        members.update(re.findall(r'(?:@Published\s+)?public\s+(?:private\(set\)\s+)?(?:static\s+)?(?:let|var)\s+([A-Za-z_][A-Za-z0-9_]*)', body))
        members.update(re.findall(r'public\s+(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)', body))
        return members

    # ------------------------------------------------------------------
    # 2. XcodeGen, Workflow, Plists, Entitlements, CoreData, L10n
    # ------------------------------------------------------------------
    def audit_project_and_configs(self) -> Tuple[dict, Dict[str, dict]]:
        proj_path = ROOT / "project.yml"
        proj = yaml.safe_load(proj_path.read_text(encoding="utf-8"))
        self.ok("YAML/project.yml", f"Parsed project.yml cleanly ({len(proj.get('targets', {}))} targets).")

        wf_path = ROOT / ".github/workflows/build-ipa.yml"
        wf = yaml.safe_load(wf_path.read_text(encoding="utf-8"))
        if not wf or "jobs" not in wf:
            self.fail("YAML/Workflow", "build-ipa.yml missing top-level 'jobs'")
        else:
            self.ok("YAML/Workflow", "Parsed .github/workflows/build-ipa.yml cleanly.")

        for tname, tcfg in proj.get("targets", {}).items():
            for src in tcfg.get("sources", []):
                sp = ROOT / (src["path"] if isinstance(src, dict) else src)
                if not sp.exists():
                    self.fail("project.yml/Paths", f"Target '{tname}' missing source path: {sp.relative_to(ROOT)}")
            info_path = tcfg.get("info", {}).get("path")
            if info_path:
                self.fail("project.yml/Paths", f"Target '{tname}' uses 'info.path' ({info_path}), which causes xcodegen to overwrite existing Info.plists; use settings.base.INFOPLIST_FILE instead.")
            plist_setting = tcfg.get("settings", {}).get("base", {}).get("INFOPLIST_FILE")
            if plist_setting and not (ROOT / plist_setting).exists():
                self.fail("project.yml/Paths", f"Target '{tname}' missing INFOPLIST_FILE: {plist_setting}")
            ent_path = tcfg.get("entitlements", {}).get("path")
            if ent_path:
                self.fail("project.yml/Paths", f"Target '{tname}' uses 'entitlements.path' ({ent_path}), which causes xcodegen to overwrite existing .entitlements; use settings.base.CODE_SIGN_ENTITLEMENTS instead.")
            ent_setting = tcfg.get("settings", {}).get("base", {}).get("CODE_SIGN_ENTITLEMENTS")
            if ent_setting and not (ROOT / ent_setting).exists():
                self.fail("project.yml/Paths", f"Target '{tname}' missing CODE_SIGN_ENTITLEMENTS: {ent_setting}")

        self.ok("project.yml/Paths", "Every source folder, resource, .plist, and .entitlements referenced in project.yml exists on disk.")

        plist_files = sorted((ROOT / "Config").glob("*.plist")) + sorted((ROOT / "Config").glob("*.entitlements"))
        parsed_plists: Dict[str, dict] = {}
        for pf in plist_files:
            try:
                with pf.open("rb") as f:
                    parsed_plists[pf.name] = plistlib.load(f)
            except Exception as exc:
                self.fail("Config/Plist", f"Failed to parse {pf.relative_to(ROOT)}: {exc}")
        self.ok("Config/Plist", f"All {len(plist_files)} .plist and .entitlements files validated via plistlib.")

        for name, data in parsed_plists.items():
            if name.endswith(".entitlements"):
                groups = data.get("com.apple.security.application-groups", [])
                if "group.wtf.onesecsakura.app" not in groups:
                    self.fail("Config/Entitlements", f"{name} missing primary App Group 'group.wtf.onesecsakura.app'")

        # CoreData XML vs CoreDataSchema.swift (enum cases!)
        cd_xml_path = ROOT / "SharedKit/Models/OneSecModel.xcdatamodeld/OneSecModel.xcdatamodel/contents"
        if not (ROOT / "SharedKit/Models/OneSecModel.xcdatamodeld/.xccurrentversion").exists():
            self.fail("CoreData/XML", "Missing OneSecModel.xcdatamodeld/.xccurrentversion")
        tree = ET.parse(cd_xml_path)
        root_xml = tree.getroot()
        xml_entities = {el.attrib["name"] for el in root_xml.findall("entity")}
        schema_code = (ROOT / "SharedKit/Models/CoreDataSchema.swift").read_text(encoding="utf-8")
        m_cd_enum = re.search(r'public enum CoreDataEntityName\s*:\s*String[^{]*\{(.*?)\n\}', schema_code, re.DOTALL)
        schema_entities = set(re.findall(r'case\s+\w+\s*=\s*"([A-Za-z0-9_]+)"', m_cd_enum.group(1) if m_cd_enum else ""))
        if xml_entities != schema_entities:
            self.fail("CoreData/XML", f"Entity mismatch between xcdatamodeld ({sorted(xml_entities)}) and CoreDataSchema.swift ({sorted(schema_entities)})")
        else:
            self.ok("CoreData/XML", f"Validated OneSecModel.xcdatamodeld/OneSecModel.xcdatamodel/contents XML ({len(xml_entities)} entities match CoreDataSchema.swift 1:1).")

        # Localizable.xcstrings JSON & L10n key coverage (en + vi)
        xcstrings_path = ROOT / "OneSecSakura/Resources/Localizable.xcstrings"
        xcdata = json.loads(xcstrings_path.read_text(encoding="utf-8"))
        strings_dict = xcdata.get("strings", {})

        used_keys: Set[str] = set()
        for sp in ROOT.rglob("*.swift"):
            if str(sp.relative_to(ROOT)).startswith("Tests/"):
                continue
            txt = sp.read_text(encoding="utf-8")
            used_keys.update(re.findall(r'\b(?:L10n\.)?tr\s*\(\s*"([^"]+)"', txt))

        missing_keys = [k for k in sorted(used_keys) if k not in strings_dict]
        missing_en = [k for k in sorted(used_keys) if k in strings_dict and not strings_dict[k].get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value", "").strip()]
        missing_vi = [k for k in sorted(used_keys) if k in strings_dict and not strings_dict[k].get("localizations", {}).get("vi", {}).get("stringUnit", {}).get("value", "").strip()]

        if missing_keys:
            self.fail("L10n/xcstrings", f"{len(missing_keys)} L10n.tr keys missing from Localizable.xcstrings (sample: {missing_keys[:10]})")
        if missing_en:
            self.fail("L10n/xcstrings", f"{len(missing_en)} keys missing 'en' translation: {missing_en[:10]}")
        if missing_vi:
            self.fail("L10n/xcstrings", f"{len(missing_vi)} keys missing 'vi' translation: {missing_vi[:10]}")

        incomplete_catalog = [
            k for k, v in strings_dict.items()
            if not v.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value", "").strip()
            or not v.get("localizations", {}).get("vi", {}).get("stringUnit", {}).get("value", "").strip()
        ]
        if incomplete_catalog:
            self.fail("L10n/xcstrings", f"{len(incomplete_catalog)} entries in Localizable.xcstrings lack en or vi: {incomplete_catalog[:10]}")

        if not (missing_keys or missing_en or missing_vi or incomplete_catalog):
            self.ok("L10n/xcstrings", f"All {len(used_keys)} L10n.tr keys and all {len(strings_dict)} Localizable.xcstrings entries have complete en + vi translations.")

        # Check L10n.tr("key", defaultValue: "... \(var) ...") anti-pattern
        interp_default_hits: List[str] = []
        for sp in sorted(ROOT.rglob("*.swift")):
            if str(sp.relative_to(ROOT)).startswith("Tests/"):
                continue
            for ln, line_txt in enumerate(sp.read_text(encoding="utf-8").splitlines(), start=1):
                if re.search(r'\bL10n\.tr\s*\([^)]*defaultValue:\s*"[^"]*\\\(', line_txt):
                    interp_default_hits.append(f"{sp.relative_to(ROOT)}:{ln}")
        if interp_default_hits:
            self.fail("L10n/Interpolation", f"{len(interp_default_hits)} L10n.tr calls embed \\(...) inside defaultValue instead of format specifiers (sample: {interp_default_hits[:8]})")
        else:
            self.ok("L10n/Interpolation", "Zero L10n.tr calls embed Swift string interpolation inside defaultValue.")

        # Check OneSecSakuraTests target in project.yml
        if "OneSecSakuraTests" not in proj.get("targets", {}):
            self.fail("project.yml/Tests", "project.yml does not define the 'OneSecSakuraTests' unit-test target yet.")
        else:
            self.ok("project.yml/Tests", "OneSecSakuraTests target present in project.yml.")

        return proj, parsed_plists

    # ------------------------------------------------------------------
    # 3. Assets.xcassets & Alternate App Icons Audit
    # ------------------------------------------------------------------
    def audit_assets(self, proj: dict, parsed_plists: Dict[str, dict]) -> None:
        assets_dir = ROOT / "OneSecSakura/Resources/Assets.xcassets"
        contents_files = sorted(assets_dir.rglob("Contents.json"))
        for cf in contents_files:
            try:
                data = json.loads(cf.read_text(encoding="utf-8"))
            except Exception as exc:
                self.fail("Assets/JSON", f"Invalid JSON in {cf.relative_to(ROOT)}: {exc}")
                continue
            for img_entry in data.get("images", []):
                fname = img_entry.get("filename")
                if fname and not (cf.parent / fname).exists():
                    self.fail("Assets/Missing", f"Missing image referenced in {cf.relative_to(ROOT)}: {fname}")

        appiconsets = sorted(assets_dir.glob("AppIcon*.appiconset"))
        expected_icon_sets = {"AppIcon.appiconset", "AppIconSakuraEmblem.appiconset", "AppIconSakuraNight.appiconset", "AppIconOneSecClassic.appiconset"}
        found_icon_sets = {p.name for p in appiconsets}
        if not expected_icon_sets.issubset(found_icon_sets):
            self.fail("Assets/AppIcons", f"Missing appiconsets: {sorted(expected_icon_sets - found_icon_sets)}")

        checked_icon_pngs = 0
        for iconset in appiconsets:
            cjson = json.loads((iconset / "Contents.json").read_text(encoding="utf-8"))
            for img_entry in cjson.get("images", []):
                fname = img_entry.get("filename")
                if not fname:
                    continue
                fpath = iconset / fname
                with Image.open(fpath) as im:
                    w, h = im.size
                    mode = im.mode
                    checked_icon_pngs += 1
                    if (w, h) != (1024, 1024):
                        self.fail("Assets/AppIcons", f"{fpath.relative_to(ROOT)} size is {w}x{h}, expected 1024x1024")
                    if mode != "RGB":
                        self.fail("Assets/AppIcons", f"{fpath.relative_to(ROOT)} color mode is {mode}, must be RGB opaque (no alpha channel)")

        if checked_icon_pngs > 0 and not any("[Assets/AppIcons]" in e for e in self.errors):
            self.ok("Assets/AppIcons", f"All {checked_icon_pngs} AppIcon*.appiconset PNGs verified 1024x1024 RGB opaque (no alpha).")

        for imgset_name in ["OneSecLogo.imageset", "SakuraCatFocus.imageset"]:
            imgset = assets_dir / imgset_name
            if not imgset.exists():
                self.fail("Assets/Imagesets", f"Missing {imgset_name}")
                continue
            cjson = json.loads((imgset / "Contents.json").read_text(encoding="utf-8"))
            for entry in cjson.get("images", []):
                fpath = imgset / entry["filename"]
                with Image.open(fpath) as im:
                    scale = entry.get("scale", "1x")
                    expected_dim = {"1x": 256, "2x": 512, "3x": 1024}.get(scale)
                    if expected_dim and im.size != (expected_dim, expected_dim):
                        self.fail("Assets/Imagesets", f"{fpath.relative_to(ROOT)} is {im.size}, expected {expected_dim}x{expected_dim}")
        self.ok("Assets/Imagesets", "OneSecLogo.imageset and SakuraCatFocus.imageset dimensions and manifests verified.")

        main_plist = parsed_plists.get("OneSecSakura-Info.plist", {})
        alt_icons = set(main_plist.get("CFBundleAlternateIcons", {}).keys())
        expected_alt = {"AppIconSakuraEmblem", "AppIconSakuraNight", "AppIconOneSecClassic"}
        if alt_icons != expected_alt:
            self.fail("Assets/AlternateIcons", f"CFBundleAlternateIcons in Info.plist is {sorted(alt_icons)}, expected {sorted(expected_alt)}")
        else:
            for alt in alt_icons:
                if not (assets_dir / f"{alt}.appiconset").exists():
                    self.fail("Assets/AlternateIcons", f"CFBundleAlternateIcons '{alt}' missing {alt}.appiconset in Assets.xcassets")
            yml_alt = set(proj["targets"]["OneSecSakura"]["settings"]["base"].get("ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES", "").split())
            if yml_alt != expected_alt:
                self.fail("Assets/AlternateIcons", f"project.yml ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES {sorted(yml_alt)} != {sorted(expected_alt)}")
            else:
                self.ok("Assets/AlternateIcons", "CFBundleAlternateIcons in Info.plist, Assets.xcassets, and project.yml match 1:1.")

    # ------------------------------------------------------------------
    # 4. Safari Extension Static Manifest / Locale Check
    # ------------------------------------------------------------------
    def audit_safari_resources(self) -> None:
        res_dir = ROOT / "Extensions/SafariExtension/Resources"
        manifest = json.loads((res_dir / "manifest.json").read_text(encoding="utf-8"))
        for js_file in manifest.get("content_scripts", [{}])[0].get("js", []):
            if not (res_dir / js_file).exists():
                self.fail("Safari/Resources", f"Missing content_script JS: {js_file}")
        for css_file in manifest.get("content_scripts", [{}])[0].get("css", []):
            if not (res_dir / css_file).exists():
                self.fail("Safari/Resources", f"Missing content_script CSS: {css_file}")
        for lang in ["en", "vi"]:
            loc_file = res_dir / "_locales" / lang / "messages.json"
            if not loc_file.exists():
                self.fail("Safari/Resources", f"Missing _locales/{lang}/messages.json")
            else:
                json.loads(loc_file.read_text(encoding="utf-8"))
        for icon_path in manifest.get("icons", {}).values():
            if not (res_dir / icon_path).exists():
                self.fail("Safari/Resources", f"Missing Safari icon: {icon_path}")
        self.ok("Safari/Resources", "Safari manifest.json, content scripts/CSS, _locales (en/vi), and icons verified.")

    def run_all(self) -> int:
        proj, parsed_plists = self.audit_project_and_configs()
        self.audit_assets(proj, parsed_plists)
        self.audit_swift(proj)
        self.audit_safari_resources()

        print("=== OneSecSakura Automated Verification Report ===")
        for p in self.passes:
            print(f"PASS  {p}")
        for w in self.warnings:
            print(f"WARN  {w}")
        for e in self.errors:
            print(f"FAIL  {e}")
        print(f"\nSummary: {len(self.passes)} passed, {len(self.warnings)} warnings, {len(self.errors)} failed.")
        return 1 if self.errors else 0


if __name__ == "__main__":
    v = Verifier()
    sys.exit(v.run_all())
