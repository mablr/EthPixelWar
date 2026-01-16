// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Ownable} from "@openzeppelin-contracts-5.1.0/access/Ownable.sol";

/// @notice Represents a single pixel in the canvas with ownership and color data
/// @dev Colors are only stored on-chain in standard mode (liteMode=false)
struct Pixel {
    /// @notice Current owner of the pixel
    address owner;
    /// @notice Highest bid amount received for this pixel
    uint256 highestBid;
    /// @notice Red component of RGB color (0-255)
    uint8 r;
    /// @notice Green component of RGB color (0-255)
    uint8 g;
    /// @notice Blue component of RGB color (0-255)
    uint8 b;
}

/// @title EthPixelWar
/// @notice A decentralized pixel art canvas where users bid on pixel ownership and set colors
/// @dev Supports both lite mode (off-chain colors) and standard mode (on-chain colors)
contract EthPixelWar is Ownable {
    /// @notice When true, colors are stored off-chain; when false, colors are stored on-chain
    bool public immutable liteMode;
    /// @notice Width of the pixel canvas grid (1-255)
    uint16 public immutable dimX;
    /// @notice Height of the pixel canvas grid (1-255)
    uint16 public immutable dimY;
    /// @notice Indicates whether the current pixel war is active
    bool public pixelWarIsActive;
    /// @notice Maps pixel IDs to their corresponding Pixel data
    mapping(uint16 => Pixel) public grid;
    /// @notice Maps addresses to their pending withdrawal amounts
    mapping(address => uint256) public pendingWithdrawals;
    /// @notice Maps pixel IDs to the timestamp of their last bid (for cooldown enforcement)
    mapping(uint16 => uint256) public lastBidTime;
    /// @notice Minimum time between consecutive bids on the same pixel (in seconds)
    uint256 public immutable bidCooldownDuration;

    /// @notice Emitted when a user places a bid on a pixel
    /// @param pixelId The ID of the pixel that was bid on
    /// @param bidder The address of the bidder
    /// @param bidAmount The amount of the bid in wei
    event PixelBid(uint16 pixelId, address bidder, uint256 bidAmount);

    /// @notice Emitted when a pixel's color is updated
    /// @param pixelId The ID of the pixel whose color was updated
    /// @param r Red component of the new color (0-255)
    /// @param g Green component of the new color (0-255)
    /// @param b Blue component of the new color (0-255)
    event ColorUpdated(uint16 pixelId, uint8 r, uint8 g, uint8 b);

    /// @notice Emitted when the pixel war ends
    event PixelWarEnded();

    /// @notice Emitted when a user withdraws their pending funds
    /// @param user The address of the user withdrawing funds
    /// @param amount The amount withdrawn in wei
    event Withdrawal(address indexed user, uint256 amount);

    /// @notice Initializes the pixel war contract with specified dimensions and settings
    /// @param _dimX Width of the pixel canvas (must be 1-255)
    /// @param _dimY Height of the pixel canvas (must be 1-255)
    /// @param _liteMode Whether to use lite mode (off-chain colors)
    /// @param _bidCooldown Cooldown duration in seconds between consecutive bids on same pixel (0 = disabled)
    /// @param _initialOwner Address of the contract owner
    constructor(uint16 _dimX, uint16 _dimY, bool _liteMode, uint256 _bidCooldown, address _initialOwner)
        Ownable(_initialOwner)
    {
        require(_dimX > 0 && _dimX <= 255 && _dimY > 0 && _dimY <= 255, "Grid dimensions must be between 1 and 255");
        liteMode = _liteMode;
        dimX = _dimX;
        dimY = _dimY;
        bidCooldownDuration = _bidCooldown;
        pixelWarIsActive = true;
    }

    modifier validPixelId(uint16 pixelId) {
        require(pixelId < dimX * dimY, "Invalid pixel id");
        _;
    }

    modifier onlyActivePixelWar() {
        require(pixelWarIsActive, "The pixel war has ended");
        _;
    }

    modifier onlyPixelOwner(uint16 pixelId) {
        require(msg.sender == grid[pixelId].owner, "Not the pixel owner");
        _;
    }

    modifier validBid(uint16 pixelId) {
        require(msg.value > grid[pixelId].highestBid, "Bid must be higher than current highest bid");
        _;
    }

    modifier bidCooldown(uint16 pixelId) {
        if (bidCooldownDuration > 0 && lastBidTime[pixelId] > 0) {
            require(block.timestamp >= lastBidTime[pixelId] + bidCooldownDuration, "Bid cooldown in effect");
        }
        _;
    }

    /// @notice Places a bid on a pixel, transferring ownership if bid is highest
    /// @param pixelId The ID of the pixel to bid on (must be < dimX * dimY)
    /// @dev Requires msg.value > current highest bid, pixel war active, and cooldown elapsed
    /// @dev Sends previous owner's bid to their pending withdrawals
    /// @dev Cannot bid on a pixel you already own
    function bid(uint16 pixelId)
        public
        payable
        validPixelId(pixelId)
        validBid(pixelId)
        onlyActivePixelWar
        bidCooldown(pixelId)
    {
        Pixel storage pixel = grid[pixelId];
        require(msg.sender != pixel.owner, "Cannot bid on your own pixel");
        if (pixel.owner != address(0)) {
            pendingWithdrawals[pixel.owner] += pixel.highestBid;
        }
        pixel.owner = msg.sender;
        pixel.highestBid = msg.value;
        lastBidTime[pixelId] = block.timestamp;

        emit PixelBid(pixelId, msg.sender, msg.value);
    }

    /// @notice Withdraws pending funds from outbid pixels
    /// @dev Follows checks-effects-interactions pattern to prevent reentrancy
    /// @dev Uses low-level call for ETH transfer
    function withdraw() public {
        uint256 amount = pendingWithdrawals[msg.sender];
        require(amount > 0, "No funds to withdraw");
        pendingWithdrawals[msg.sender] = 0;
        (bool success,) = payable(msg.sender).call{value: amount}("");
        require(success, "Withdrawal failed");
        emit Withdrawal(msg.sender, amount);
    }

    /// @notice Updates the color of a pixel (only callable by pixel owner in standard mode)
    /// @param pixelId The ID of the pixel to update (must be < dimX * dimY)
    /// @param red Red component of the new color (0-255)
    /// @param green Green component of the new color (0-255)
    /// @param blue Blue component of the new color (0-255)
    /// @dev Only pixel owner can call this function
    /// @dev Only works when pixel war is active
    /// @dev Color is stored on-chain only in standard mode (not lite mode)
    function updateColor(uint16 pixelId, uint8 red, uint8 green, uint8 blue)
        public
        validPixelId(pixelId)
        onlyPixelOwner(pixelId)
        onlyActivePixelWar
    {
        if (!liteMode) {
            grid[pixelId].r = red;
            grid[pixelId].g = green;
            grid[pixelId].b = blue;
        }
        emit ColorUpdated(pixelId, red, green, blue);
    }

    /// @notice Ends the current pixel war, allowing winners to claim their bids
    /// @dev Only callable by contract owner
    /// @dev Adds all pixel owners' bids to their pending withdrawals
    /// @dev After calling, no more bidding or color updates are allowed
    function endPixelWar() public onlyOwner onlyActivePixelWar {
        pixelWarIsActive = false;

        for (uint16 pixelId = 0; pixelId < dimX * dimY; pixelId++) {
            Pixel storage pixel = grid[pixelId];
            if (pixel.owner != address(0) && pixel.highestBid > 0) {
                pendingWithdrawals[pixel.owner] += pixel.highestBid;
            }
        }

        emit PixelWarEnded();
    }
}
