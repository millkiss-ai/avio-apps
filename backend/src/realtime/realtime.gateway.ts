import { OnGatewayConnection, SubscribeMessage, WebSocketGateway, WebSocketServer } from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';

@WebSocketGateway({ cors: { origin: true, credentials: true } })
export class RealtimeGateway implements OnGatewayConnection {
  @WebSocketServer()
  server!: Server;

  handleConnection(client: Socket) {
    client.emit('connected', { socketId: client.id });
  }

  @SubscribeMessage('conversation.join')
  joinConversation(client: Socket, conversationId: string) {
    client.join(`conversation:${conversationId}`);
  }

  @SubscribeMessage('conversation.message')
  relayMessage(client: Socket, payload: { conversationId: string; message: unknown }) {
    this.server.to(`conversation:${payload.conversationId}`).emit('conversation.message', payload.message);
  }
}
