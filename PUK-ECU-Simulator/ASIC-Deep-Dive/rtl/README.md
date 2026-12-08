# RTL guard prototype

This directory contains the first RTL implementation of the two unsafe cases documented in `../Test-HardwareContract.ps1`: stale scheduled edges after epoch changes, and stretched high pulses when the host event stream stalls.

## Contract implemented

- `clk_ref` is the event timebase; every rising clock edge advances `tick_count` by one.
- Invalidation has priority over compare dispatch on the same clock. It changes the active epoch, clears all pending compares, and drives every output low.
- Each channel may hold one pending compare. A scheduled event must use the active epoch and be at least one tick in the future, within the committed inclusive coverage horizon.
- A compare whose deadline is missed is discarded and causes a sticky `fault_late_event`; the fabric fails low.
- A high event must carry a nonzero `arm_min_high_ticks`. Its falling deadline is enforced locally even if the host stops sending events. A low event arriving early waits until that minimum width has elapsed.
- If the host fails to extend the coverage horizon before it expires, `fault_underrun` is latched and outputs fail low.
- Horizon commits may happen on the same cycle as compare dispatch. They do not pause the event engine. New events are accepted against the previously committed horizon, so commit a horizon before arming events inside it.
- Fault flags are sticky until `clear_faults`; outputs remain disabled after an underrun or late event until the controller invalidates/reinitializes the epoch and recommits a valid horizon.

## Integration requirements

The host interface shown here is synchronous to `clk_ref`. Put an asynchronous FIFO or a reviewed request/acknowledge CDC bridge in front of it when the host has another clock. Do not synchronize multi-bit commands one bit at a time.

The block holds one compare per channel; it is a local output guard, not a complete ECU profile engine or deep event FIFO. The upstream FPGA/MCU must generate a look-ahead event stream and obey `arm_ready`. Channel mapping, event ordering for equal timestamps, CKP/CMP tooth tables, capture input, and profile validation are outside this module.

This RTL only drives logic-level outputs. Add and validate the board's protection, level translation, isolation, output driver, analog sensor DAC/filters, and connector pinout from the selected ECU's electrical specification. Do not connect these outputs directly to vehicle ECU pins.

## Status

Proof-of-concept RTL for FPGA evaluation. It has not been linted, simulated, synthesized, placed/routed, measured on a board, or submitted to a foundry. The 100 MHz reference in the architecture notes is an initial assumption, not a locked requirement. No foundry PDK, production DRC/LVS, STA corners, DFT, package, or manufacturing test collateral is included.
