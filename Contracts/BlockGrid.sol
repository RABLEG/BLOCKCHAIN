// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Enumerable.sol";

/**
 * @title BlockGrid
 * @dev A decentralized grid-based asset management system
 * Users can purchase, develop, and trade virtual grid plots as NFTs
 */
contract BlockGrid is ERC721, ERC721Enumerable, Ownable, ReentrancyGuard {
    
    // Struct to represent a grid plot
    struct GridPlot {
        uint256 x;
        uint256 y;
        address owner;
        uint256 developmentLevel;
        uint256 lastUpgrade;
        bool isForSale;
        uint256 salePrice;
    }
    
    // Constants
    uint256 public constant GRID_SIZE = 100; // 100x100 grid
    uint256 public constant BASE_PLOT_PRICE = 0.01 ether;
    uint256 public constant UPGRADE_COST = 0.005 ether;
    uint256 public constant MAX_DEVELOPMENT_LEVEL = 5;
    
    // State variables
    mapping(uint256 => GridPlot) public gridPlots;
    mapping(uint256 => mapping(uint256 => uint256)) public coordinateToTokenId;
    uint256 private _tokenIdCounter;
    
    // Events
    event PlotPurchased(uint256 indexed tokenId, address indexed buyer, uint256 x, uint256 y, uint256 price);
    event PlotUpgraded(uint256 indexed tokenId, address indexed owner, uint256 newLevel);
    event PlotListedForSale(uint256 indexed tokenId, address indexed owner, uint256 price);
    event PlotSold(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 price);
    
    constructor() ERC721("BlockGrid", "BGRID") Ownable(msg.sender) {}
    
    // Required overrides for multiple inheritance
    function _update(address to, uint256 tokenId, address auth) 
        internal 
        override(ERC721, ERC721Enumerable) 
        returns (address) 
    {
        return super._update(to, tokenId, auth);
    }
    
    function _increaseBalance(address account, uint128 value) 
        internal 
        override(ERC721, ERC721Enumerable) 
    {
        super._increaseBalance(account, value);
    }
    
    function supportsInterface(bytes4 interfaceId) 
        public 
        view 
        override(ERC721, ERC721Enumerable) 
        returns (bool) 
    {
        return super.supportsInterface(interfaceId);
    }
    
    /**
     * @dev Core Function 1: Purchase a grid plot
     * @param _x X coordinate of the plot
     * @param _y Y coordinate of the plot
     */
    function purchasePlot(uint256 _x, uint256 _y) external payable nonReentrant {
        require(_x < GRID_SIZE && _y < GRID_SIZE, "Coordinates out of bounds");
        require(coordinateToTokenId[_x][_y] == 0, "Plot already owned");
        require(msg.value >= BASE_PLOT_PRICE, "Insufficient payment");
        
        _tokenIdCounter++;
        uint256 tokenId = _tokenIdCounter;
        
        // Create the grid plot
        gridPlots[tokenId] = GridPlot({
            x: _x,
            y: _y,
            owner: msg.sender,
            developmentLevel: 1,
            lastUpgrade: block.timestamp,
            isForSale: false,
            salePrice: 0
        });
        
        // Map coordinates to token ID
        coordinateToTokenId[_x][_y] = tokenId;
        
        // Mint NFT to buyer
        _mint(msg.sender, tokenId);
        
        // Refund excess payment
        if (msg.value > BASE_PLOT_PRICE) {
            payable(msg.sender).transfer(msg.value - BASE_PLOT_PRICE);
        }
        
        emit PlotPurchased(tokenId, msg.sender, _x, _y, BASE_PLOT_PRICE);
    }
    
    /**
     * @dev Core Function 2: Upgrade development level of a plot
     * @param _tokenId Token ID of the plot to upgrade
     */
    function upgradePlot(uint256 _tokenId) external payable nonReentrant {
        require(_exists(_tokenId), "Plot does not exist");
        require(ownerOf(_tokenId) == msg.sender, "Not the plot owner");
        require(msg.value >= UPGRADE_COST, "Insufficient payment for upgrade");
        
        GridPlot storage plot = gridPlots[_tokenId];
        require(plot.developmentLevel < MAX_DEVELOPMENT_LEVEL, "Maximum development level reached");
        require(block.timestamp >= plot.lastUpgrade + 1 days, "Must wait 24 hours between upgrades");
        
        // Upgrade the plot
        plot.developmentLevel++;
        plot.lastUpgrade = block.timestamp;
        
        // Refund excess payment
        if (msg.value > UPGRADE_COST) {
            payable(msg.sender).transfer(msg.value - UPGRADE_COST);
        }
        
        emit PlotUpgraded(_tokenId, msg.sender, plot.developmentLevel);
    }
    
    /**
     * @dev Core Function 3: Trade plots (list for sale and purchase)
     * @param _tokenId Token ID of the plot
     * @param _price Sale price in wei (0 to remove from sale)
     */
    function listPlotForSale(uint256 _tokenId, uint256 _price) external {
        require(_exists(_tokenId), "Plot does not exist");
        require(ownerOf(_tokenId) == msg.sender, "Not the plot owner");
        
        GridPlot storage plot = gridPlots[_tokenId];
        
        if (_price == 0) {
            // Remove from sale
            plot.isForSale = false;
            plot.salePrice = 0;
        } else {
            // List for sale
            plot.isForSale = true;
            plot.salePrice = _price;
            emit PlotListedForSale(_tokenId, msg.sender, _price);
        }
    }
    
    /**
     * @dev Purchase a plot that's listed for sale
     * @param _tokenId Token ID of the plot to purchase
     */
    function buyPlot(uint256 _tokenId) external payable nonReentrant {
        require(_exists(_tokenId), "Plot does not exist");
        
        GridPlot storage plot = gridPlots[_tokenId];
        require(plot.isForSale, "Plot not for sale");
        require(msg.value >= plot.salePrice, "Insufficient payment");
        require(ownerOf(_tokenId) != msg.sender, "Cannot buy your own plot");
        
        address seller = ownerOf(_tokenId);
        uint256 salePrice = plot.salePrice;
        
        // Remove from sale
        plot.isForSale = false;
        plot.salePrice = 0;
        
        // Transfer the NFT
        _transfer(seller, msg.sender, _tokenId);
        
        // Pay the seller (contract takes no commission)
        payable(seller).transfer(salePrice);
        
        // Refund excess payment
        if (msg.value > salePrice) {
            payable(msg.sender).transfer(msg.value - salePrice);
        }
        
        emit PlotSold(_tokenId, seller, msg.sender, salePrice);
    }
    
    // View functions
    function getPlotInfo(uint256 _tokenId) external view returns (GridPlot memory) {
        require(_exists(_tokenId), "Plot does not exist");
        return gridPlots[_tokenId];
    }
    
    function getPlotByCoordinates(uint256 _x, uint256 _y) external view returns (GridPlot memory) {
        require(_x < GRID_SIZE && _y < GRID_SIZE, "Coordinates out of bounds");
        uint256 tokenId = coordinateToTokenId[_x][_y];
        require(tokenId != 0, "No plot at these coordinates");
        return gridPlots[tokenId];
    }
    
    function isPlotAvailable(uint256 _x, uint256 _y) external view returns (bool) {
        return _x < GRID_SIZE && _y < GRID_SIZE && coordinateToTokenId[_x][_y] == 0;
    }
    
    // Owner functions
    function withdraw() external onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to withdraw");
        payable(owner()).transfer(balance);
    }
    
    // Internal helper function to check if token exists
    function _exists(uint256 tokenId) internal view returns (bool) {
        return _ownerOf(tokenId) != address(0);
    }
}
