export interface ServerInfo {
  id: number;
  name: string;
  ip: string;
  port: number;
  user: string;
  authType: string;
  password: string;
  keyId: number;
  tags: string[];
  autoConnect: boolean;
  altUrl?: string;
  envs?: Record<string, string>;
  logoUrl?: string;
  geo?: string;
  proxyCommand?: string;
  jumpIds?: number[];
  fileTransport?: string;
  allowLegacyAlgorithms?: boolean;
  scriptDir?: string;
  customSystemType?: string;
  sudoPwd?: string;
  disabledCmdTypes?: string[];
  diskCountsNetwork?: boolean;
  preferTempDev?: string;
  tempIsCelsius?: boolean;
  netDev?: string;
  pveAddr?: string;
  pveUseToken?: boolean;
  pveTokenId?: string;
  pveTokenSecret?: string;
  pvePwd?: string;
  bmcAddr?: string;
  bmcUser?: string;
  bmcPwd?: string;
  wolMac?: string;
  wolIp?: string;
  wolPwd?: string;
}

export interface Snippet {
  id: number;
  name: string;
  script: string;
  tags: string[];
}

export interface PrivateKeyInfo {
  id: number;
  name: string;
  type: string;
  pem: string;
}
