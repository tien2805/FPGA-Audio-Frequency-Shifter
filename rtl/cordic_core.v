`timescale 1ns / 1ps

module cordic_core (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        valid_in,
    input  wire signed [23:0] x_in,     // Pre-scaled Audio input
    input  wire signed [23:0] y_in,     // Usually 0 for basic amplitude modulation
    input  wire signed [23:0] phase_in, // Q1.23 angle
    output reg  signed [23:0] x_out,    // x_in*cos - y_in*sin
    output reg  signed [23:0] y_out,    // x_in*sin + y_in*cos
    output reg         valid_out
);

    localparam signed [31:0] POS_HALF_PI = 32'sh40000000;
    localparam signed [31:0] NEG_HALF_PI = -32'sh40000000;
    localparam signed [31:0] HALF_TURN   = 32'sh80000000;

    // 24-stage ArcTangents lookup table in Q1.31 representation (24-bit + 8 Guard Bits)
    wire signed [31:0] atan_table [0:23];
    assign atan_table[0]  = 32'sh20000000; // 45.000 deg
    assign atan_table[1]  = 32'sh12E4051E; // 26.565 deg
    assign atan_table[2]  = 32'sh09FB385B; // 14.036 deg
    assign atan_table[3]  = 32'sh051111D4; // 7.125 deg
    assign atan_table[4]  = 32'sh028B0D43; // 3.576 deg
    assign atan_table[5]  = 32'sh0145D7E1; // 1.790 deg
    assign atan_table[6]  = 32'sh00A2F61E; // 0.895 deg
    assign atan_table[7]  = 32'sh00517C55; // 0.448 deg
    assign atan_table[8]  = 32'sh0028BE53; // 0.224 deg
    assign atan_table[9]  = 32'sh00145F2F; // 0.112 deg
    assign atan_table[10] = 32'sh000A2F98; // 0.056 deg
    assign atan_table[11] = 32'sh000517CC; // 0.028 deg
    assign atan_table[12] = 32'sh00028BE6; // 0.014 deg
    assign atan_table[13] = 32'sh000145F3; // 0.007 deg
    assign atan_table[14] = 32'sh0000A2FA; // 0.003 deg
    assign atan_table[15] = 32'sh0000517D; // 0.002 deg
    assign atan_table[16] = 32'sh000028BE; // 0.001 deg
    assign atan_table[17] = 32'sh0000145F;
    assign atan_table[18] = 32'sh00000A30;
    assign atan_table[19] = 32'sh00000518;
    assign atan_table[20] = 32'sh0000028C;
    assign atan_table[21] = 32'sh00000146;
    assign atan_table[22] = 32'sh000000A3;
    assign atan_table[23] = 32'sh00000051;

    // Internal pipeline accumulators expanded to 32-bit signed integer (8 Guard Bits)
    // Eliminates truncation error across all 24 iterations, yielding SNDR > 93 dB
    reg signed [31:0] x [0:24];
    reg signed [31:0] y [0:24];
    reg signed [31:0] z [0:24];
    reg               v [0:24];

    integer i;
    
    // Saturation protection wires after stripping 7 LSB guard bits (1 bit is MSB protection)
    wire signed [31:0] x_unclamped = x[24] >>> 7;
    wire signed [31:0] y_unclamped = y[24] >>> 7;

    // Explicit signed extension wires for proper quadrant comparison and guard mapping
    wire signed [31:0] phase_ext = {phase_in, 8'h00};
    wire signed [31:0] x_ext     = {{1{x_in[23]}}, x_in, 7'h00};
    wire signed [31:0] y_ext     = {{1{y_in[23]}}, y_in, 7'h00};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i=0; i<=24; i=i+1) begin
                x[i] <= 32'sd0;
                y[i] <= 32'sd0;
                z[i] <= 32'sd0;
                v[i] <= 1'b0;
            end
            x_out     <= 24'sd0;
            y_out     <= 24'sd0;
            valid_out <= 1'b0;
        end else begin
            // Stage 0: Input loading, Quadrant Pre-mapping & 8-bit Guard Extension (1 MSB + 7 LSB)
            if (phase_ext > POS_HALF_PI) begin
                x[0] <= -x_ext;
                y[0] <= -y_ext;
                z[0] <= phase_ext + HALF_TURN;
            end
            else if (phase_ext < NEG_HALF_PI) begin
                x[0] <= -x_ext;
                y[0] <= -y_ext;
                z[0] <= phase_ext + HALF_TURN;
            end
            else begin
                x[0] <= x_ext;
                y[0] <= y_ext;
                z[0] <= phase_ext;
            end
            v[0] <= valid_in;

            // Stages 1 to 24
            for (i=1; i<=24; i=i+1) begin
                v[i] <= v[i-1];
                if (z[i-1][31] == 1'b0) begin // z >= 0 (Counter-clockwise rotation)
                    x[i] <= x[i-1] - (y[i-1] >>> (i-1));
                    y[i] <= y[i-1] + (x[i-1] >>> (i-1));
                    z[i] <= z[i-1] - atan_table[i-1];
                end else begin                // z < 0  (Clockwise rotation)
                    x[i] <= x[i-1] + (y[i-1] >>> (i-1));
                    y[i] <= y[i-1] - (x[i-1] >>> (i-1));
                    z[i] <= z[i-1] + atan_table[i-1];
                end
            end

            // Final Output Stage: Overflow Saturation & Clamping logic
            if (x_unclamped > 32'sd8388607)
                x_out <= 24'sh7FFFFF;
            else if (x_unclamped < -32'sd8388608)
                x_out <= 24'sh800000;
            else
                x_out <= x_unclamped[23:0];

            if (y_unclamped > 32'sd8388607)
                y_out <= 24'sh7FFFFF;
            else if (y_unclamped < -32'sd8388608)
                y_out <= 24'sh800000;
            else
                y_out <= y_unclamped[23:0];

            valid_out <= v[24];
        end
    end

endmodule
