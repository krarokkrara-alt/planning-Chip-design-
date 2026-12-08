// PUK Signal Fabric: synchronous event/output guard prototype.
// This is FPGA/RTL proof-of-concept logic, not a qualified ASIC block.
// clk_ref is the timebase: one counter tick per rising edge.
module puk_event_guard #(
    parameter int CHANNELS = 8,
    parameter int TICK_W   = 64,
    parameter int EPOCH_W  = 32,
    parameter int CH_W     = (CHANNELS <= 2) ? 1 : $clog2(CHANNELS)
) (
    input  logic                  clk_ref,
    input  logic                  rst_n,

    // Epoch change has priority over all event compares on the same edge.
    input  logic                  invalidate_valid,
    input  logic [EPOCH_W-1:0]    invalidate_epoch,

    // Host may extend the valid event horizon, but may not shorten it.
    input  logic                  commit_valid,
    input  logic [EPOCH_W-1:0]    commit_epoch,
    input  logic [TICK_W-1:0]     commit_covered_until,

    // One outstanding compare per channel. Values describe output level.
    input  logic                  arm_valid,
    output logic                  arm_ready,
    input  logic [CH_W-1:0]       arm_channel,
    input  logic [EPOCH_W-1:0]    arm_epoch,
    input  logic [TICK_W-1:0]     arm_tick,
    input  logic                  arm_value,
    // Nonzero on a rising event enables a local minimum-high deadline.
    input  logic [TICK_W-1:0]     arm_min_high_ticks,

    input  logic                  clear_faults,

    output logic [CHANNELS-1:0]   signal_out,
    output logic [EPOCH_W-1:0]    active_epoch,
    output logic [TICK_W-1:0]     tick_count,
    output logic                  fault_underrun,
    output logic                  fault_late_event,
    output logic                  fault_protocol
);
    logic coverage_valid;
    logic [TICK_W-1:0] covered_until;

    logic [CHANNELS-1:0] pending;
    logic [TICK_W-1:0] event_tick [CHANNELS];
    logic [EPOCH_W-1:0] event_epoch [CHANNELS];
    logic event_value [CHANNELS];
    logic [TICK_W-1:0] event_min_high [CHANNELS];

    logic [CHANNELS-1:0] min_high_active;
    logic [TICK_W-1:0] min_high_deadline [CHANNELS];

    logic arm_channel_in_range;
    logic arm_time_in_range;
    logic arm_guard_no_overflow;

    always_comb begin
        arm_channel_in_range = (int'(arm_channel) < CHANNELS);
        arm_time_in_range = coverage_valid &&
                            (arm_epoch == active_epoch) &&
                            (arm_tick > tick_count) &&
                            (arm_tick <= covered_until);
        arm_guard_no_overflow =
            (arm_min_high_ticks == '0) ||
            (arm_min_high_ticks <= ({TICK_W{1'b1}} - arm_tick));
        if (arm_channel_in_range)
            arm_ready = !pending[arm_channel] && !invalidate_valid;
        else
            arm_ready = 1'b0;
    end

    integer i;
    always_ff @(posedge clk_ref or negedge rst_n) begin
        if (!rst_n) begin
            tick_count        <= '0;
            active_epoch      <= '0;
            coverage_valid   <= 1'b0;
            covered_until    <= '0;
            signal_out       <= '0;
            pending          <= '0;
            min_high_active  <= '0;
            fault_underrun   <= 1'b0;
            fault_late_event <= 1'b0;
            fault_protocol   <= 1'b0;
            for (i = 0; i < CHANNELS; i = i + 1) begin
                event_tick[i]       <= '0;
                event_epoch[i]      <= '0;
                event_value[i]      <= 1'b0;
                event_min_high[i]   <= '0;
                min_high_deadline[i]<= '0;
            end
        end else begin
            tick_count <= tick_count + 1'b1;

            if (clear_faults) begin
                fault_underrun   <= 1'b0;
                fault_late_event <= 1'b0;
                fault_protocol   <= 1'b0;
            end

            // Safety priority: invalidation flushes all old compares and outputs.
            if (invalidate_valid) begin
                active_epoch     <= invalidate_epoch;
                coverage_valid  <= 1'b0;
                signal_out      <= '0;
                pending         <= '0;
                min_high_active <= '0;
            end else if (coverage_valid && (tick_count > covered_until)) begin
                // Host stall/underrun is handled locally; outputs fail low.
                fault_underrun  <= 1'b1;
                coverage_valid <= 1'b0;
                signal_out     <= '0;
                pending        <= '0;
                min_high_active <= '0;
            end else begin
                // Commit the next valid horizon without pausing event compares.
                if (commit_valid) begin
                    if ((commit_epoch == active_epoch) &&
                        (!coverage_valid || (commit_covered_until >= covered_until)) &&
                        (commit_covered_until >= tick_count)) begin
                        covered_until   <= commit_covered_until;
                        coverage_valid <= 1'b1;
                    end else begin
                        fault_protocol <= 1'b1;
                    end
                end

                if (arm_valid && arm_ready) begin
                    if (arm_time_in_range && arm_guard_no_overflow &&
                        ((arm_value && (arm_min_high_ticks != '0)) ||
                         (!arm_value && (arm_min_high_ticks == '0)))) begin
                        pending[arm_channel]        <= 1'b1;
                        event_tick[arm_channel]     <= arm_tick;
                        event_epoch[arm_channel]    <= arm_epoch;
                        event_value[arm_channel]    <= arm_value;
                        event_min_high[arm_channel] <= arm_min_high_ticks;
                    end else begin
                        fault_protocol <= 1'b1;
                    end
                end

                for (i = 0; i < CHANNELS; i = i + 1) begin
                    if (min_high_active[i] &&
                        (tick_count >= min_high_deadline[i])) begin
                        signal_out[i]      <= 1'b0;
                        min_high_active[i] <= 1'b0;
                    end

                    if (pending[i]) begin
                        if (event_epoch[i] != active_epoch) begin
                            // A stale compare is consumed without producing an edge.
                            pending[i] <= 1'b0;
                        end else if (tick_count > event_tick[i]) begin
                            // Never emit a late edge: stop the fabric instead.
                            fault_late_event <= 1'b1;
                            coverage_valid  <= 1'b0;
                            signal_out      <= '0;
                            pending         <= '0;
                            min_high_active <= '0;
                        end else if (tick_count == event_tick[i]) begin
                            if (!event_value[i] && min_high_active[i] &&
                                (tick_count < min_high_deadline[i])) begin
                                // Preserve the local minimum pulse width. The
                                // requested low edge waits until the deadline.
                            end else begin
                                signal_out[i] <= event_value[i];
                                pending[i]    <= 1'b0;
                                if (event_value[i] &&
                                    (event_min_high[i] != '0)) begin
                                    min_high_active[i]  <= 1'b1;
                                    min_high_deadline[i] <=
                                        event_tick[i] + event_min_high[i];
                                end else if (!event_value[i]) begin
                                    min_high_active[i] <= 1'b0;
                                end
                            end
                        end
                    end
                end
            end
        end
    end
endmodule
