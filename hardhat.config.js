import "@nomicfoundation/hardhat-ethers";

const DEFAULT_RPC = "https://bsc-dataseed.binance.org";

const config = {
  solidity: {
    version: "0.8.20",
    settings: {
      optimizer: { enabled: true, runs: 200 },
    },
  },
  networks: {
    bsc: {
      type: "http",
      url: process.env.BSC_RPC_URL || DEFAULT_RPC,
      chainId: 56,
      accounts: process.env.DEPLOYER_KEY ? [process.env.DEPLOYER_KEY] : [],
    },
  },
};

export default config;
