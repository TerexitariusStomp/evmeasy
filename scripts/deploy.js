import { readFileSync } from "fs";
import { ethers } from "ethers";
import { fileURLToPath } from "url";
import path from "path";

// LayerZero endpoint for BSC mainnet.
const LZ_ENDPOINT =
  process.env.LZ_ENDPOINT || "0x3c2269811836af69497e5f486a85d7316753cf62";

async function main() {
  const __filename = fileURLToPath(import.meta.url);
  const __dirname = path.dirname(__filename);
  const artifactPath = path.join(
    __dirname,
    "../artifacts/contracts/REFLECT.sol/EASY.json"
  );
  const artifact = JSON.parse(readFileSync(artifactPath, "utf8"));

  const rpcUrl = process.env.BSC_RPC_URL || "https://bsc-dataseed.binance.org";
  const privateKey = process.env.DEPLOYER_KEY;

  if (!privateKey) {
    throw new Error("DEPLOYER_KEY env var is required");
  }

  const provider = new ethers.JsonRpcProvider(rpcUrl);
  const wallet = new ethers.Wallet(privateKey, provider);

  const balance = await provider.getBalance(wallet.address);
  console.log("Deployer:", wallet.address);
  console.log("Balance:", ethers.formatEther(balance), "BNB");

  if (balance === 0n) {
    throw new Error("Deployer has 0 BNB for gas");
  }

  const factory = new ethers.ContractFactory(
    artifact.abi,
    artifact.bytecode,
    wallet
  );

  const endpoint = ethers.getAddress(LZ_ENDPOINT);
  const contract = await factory.deploy(endpoint);
  const receipt = await contract.deploymentTransaction()?.wait();

  console.log("Tx hash:", contract.deploymentTransaction()?.hash);
  console.log("EASY deployed to:", contract.target);
  console.log("Gas used:", receipt?.gasUsed?.toString());
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
