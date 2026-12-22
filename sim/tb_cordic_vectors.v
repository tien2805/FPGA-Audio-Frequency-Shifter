`timescale 1ns / 1ps

// Streams cordic_in.hex through cordic_core, one vector per clock, and writes
// every valid output to cordic_out.hex. See check_cordic_vectors.py.
module tb_cordic_vectors;

    localparam NUM_VECTORS = 24800;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg valid_in = 1'b0;
    reg signed [23:0] x_in = 24'sd0;
    reg signed [23:0] phase_in = 24'sd0;
    wire signed [23:0] x_out;
    wire signed [23:0] y_out;
    wire valid_out;

    reg [47:0] vectors [0:NUM_VECTORS-1];
    integer i;
    integer fd;

    cordic_core u_uut (
        .clk       (clk),
        .rst_n     (rst_n),
        .valid_in  (valid_in),
        .x_in      (x_in),
        .y_in      (24'sd0),
        .phase_in  (phase_in),
        .x_out     (x_out),
        .y_out     (y_out),
        .valid_out (valid_out)
    );

    always #10 clk = ~clk;

    always @(negedge clk)
        if (valid_out) $fwrite(fd, "%06X%06X\n", x_out & 24'hFFFFFF, y_out & 24'hFFFFFF);

    initial begin
        fd = $fopen("cordic_out.hex", "w");
        $readmemh("cordic_in.hex", vectors);
        #45 rst_n = 1'b1;
        for (i = 0; i < NUM_VECTORS; i = i + 1) begin
            @(negedge clk);
            valid_in = 1'b1;
            x_in     = vectors[i][47:24];
            phase_in = vectors[i][23:0];
        end
        @(negedge clk) valid_in = 1'b0;
        repeat (40) @(negedge clk);
        $fclose(fd);
        $finish;
    end

endmodule
