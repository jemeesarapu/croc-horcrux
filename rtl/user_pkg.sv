// Copyright 2024 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Authors:
// - Philippe Sauter <phsauter@iis.ee.ethz.ch>

`include "obi/typedef.svh"

package user_pkg;

  //////////////////
  // User Manager //
  //////////////////

  // None


  ///////////////////////
  // User Subordinates //
  ///////////////////////

  // NEW_JM: HORCRUX address allocation
  localparam bit [31:0] UserHorcruxAddrOffset =
      croc_pkg::UserBaseAddr;

  localparam bit [31:0] UserHorcruxAddrRange =
      32'h0000_0020;

  /// Enum with user domain demultiplexer subordinate idxs
  typedef enum bit [4:0] {
    UserError   = 0,
    UserHorcrux = 1  // NEW_JM: Replaces UserDesign
  } user_demux_outputs_e;

  /// Address rules given to user domain demultiplexer
  localparam croc_pkg::addr_map_rule_t [0:0] UserAddrMap = '{
    '{
      idx:        UserHorcrux,
      start_addr: UserHorcruxAddrOffset,
      end_addr:   UserHorcruxAddrOffset + UserHorcruxAddrRange
    }
  };

  // All addresses outside the defined address rules
  // go to the error subordinate.

  // +1 for additional OBI error
  localparam int unsigned NumDemuxSbr = $size(UserAddrMap) + 1;

endpackage
