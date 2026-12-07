import { PrismaClient } from '@prisma/client';

interface MinimalWebSocket {
  on(event: string, listener: (...args: any[]) => void): this;
  send(data: string): void;
}

interface ActiveSession {
  consultationId: string;
  dbRecordId?: string;
  userId: string;
  expertId: string;
  expertName: string;
  socket: MinimalWebSocket;
  startedAt: number;
  durationSeconds: number;
  timer: NodeJS.Timeout | null;
}

export class ConsultationSocketHub {
  private static sessions = new Map<string, ActiveSession>();
  private static prisma = new PrismaClient();

  public static handleConnection(socket: MinimalWebSocket, authenticatedUserId: string) {
    let currentSessionId: string | null = null;

    socket.on('message', async (raw: string) => {
      try {
        const payload = JSON.parse(raw.toString());

        switch (payload.event) {
          case 'join_consultation': {
            const { consultationId, expertId, expertName } = payload.data;
            const userId = authenticatedUserId;
            currentSessionId = consultationId;

            let dbRecordId: string | undefined;

            if (userId) {
              const user = await this.prisma.user.findUnique({
                where: { id: userId },
                include: { entitlement: true },
              });
              if (user) {
                const record = await this.prisma.consultation.create({
                  data: {
                    userId: user.id,
                    expertId: expertId || '1',
                    expertName: expertName || 'Acharya Suresh Kumar',
                    type: 'chat',
                    status: 'active',
                    ratePerMinute: 20.0,
                    durationSeconds: 0,
                  },
                });
                dbRecordId = record.id;
              }
            }

            const session: ActiveSession = {
              consultationId,
              dbRecordId,
              userId,
              expertId,
              expertName: expertName || 'Vedic Expert',
              socket,
              startedAt: Date.now(),
              durationSeconds: 0,
              timer: null,
            };

            session.timer = setInterval(async () => {
              session.durationSeconds += 60;
              const elapsedMins = Math.floor(session.durationSeconds / 60);

              if (session.dbRecordId) {
                await this.prisma.consultation.update({
                  where: { id: session.dbRecordId },
                  data: { durationSeconds: session.durationSeconds },
                }).catch(() => {});
              }

              socket.send(
                JSON.stringify({
                  event: 'billing_tick',
                  data: {
                    elapsedMinutes: elapsedMins,
                  },
                })
              );
            }, 60000);

            this.sessions.set(consultationId, session);

            socket.send(
              JSON.stringify({
                event: 'consultation_joined',
                data: {
                  consultationId,
                  expertName: session.expertName,
                },
              })
            );
            break;
          }

          case 'send_message': {
            const { consultationId, text, sender } = payload.data;
            const session = this.sessions.get(consultationId);
            if (!session) return;

            socket.send(
              JSON.stringify({
                event: 'message_ack',
                data: { text, sender, timestamp: new Date().toISOString() },
              })
            );
            break;
          }

          case 'end_consultation': {
            const { consultationId } = payload.data;
            await this.endSession(consultationId);
            break;
          }
        }
      } catch (err) {
        console.error('WebSocket message error:', err);
      }
    });

    socket.on('close', async () => {
      if (currentSessionId) {
        await this.endSession(currentSessionId);
      }
    });
  }

  private static async endSession(consultationId: string) {
    const session = this.sessions.get(consultationId);
    if (!session) return;

    if (session.timer) {
      clearInterval(session.timer);
      session.timer = null;
    }

    if (session.dbRecordId) {
      try {
        const mins = Math.ceil(session.durationSeconds / 60);
        await this.prisma.consultation.update({
          where: { id: session.dbRecordId },
          data: {
            status: 'completed',
            durationSeconds: session.durationSeconds,
            totalCost: mins * 20.0,
            endedAt: new Date(),
          },
        });
      } catch (e) {
        console.error('Error closing consultation record in Supabase:', e);
      }
    }

    this.sessions.delete(consultationId);
  }
}
