import { getMobileAuthOwner, subscribeMobileAuthOwner } from '@/auth/authOwnerGeneration';

export const getSelfHostedRelayRouteGeneration = () => getMobileAuthOwner().generation;
export const subscribeSelfHostedRelayRoute = subscribeMobileAuthOwner;
