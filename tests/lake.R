library(portActivityR)
if (requireNamespace("DBI",quietly=TRUE) && requireNamespace("duckdb",quietly=TRUE) &&
    utils::packageVersion("duckdb") >= "2.0.1") {
  work<-tempfile("pw-lake-")
  dir.create(work)
  run <- function() {
    d<-pw_demo();db<-pw_open(d)
    f<-file.path(work,"synthetic.csv")
    utils::write.csv(d,f,row.names=FALSE)
    p<-file.path(work,"lake-A")
    pw_lake_build(f,p,fields=c("portcalls","import","export"))
    l<-pw_lake_open(p)
    on.exit(pw_lake_close(l),add=TRUE)
    a<-pw_select(db,c("Demo Harbour","Demo Bay"),"2024-02-01","2024-02-29",fields=c("portcalls","import"))
    b<-pw_select(l,c("Demo Harbour","Demo Bay"),"2024-02-01","2024-02-29",fields=c("portcalls","import"))
    attr(a,"pw_provenance")<-NULL;attr(b,"pw_provenance")<-NULL
    stopifnot(isTRUE(all.equal(a,b)),inherits(b$date,"Date"))
    for(period in c("month","week","year")) {
      a<-pw_summarise(db,c("Demo Harbour","Demo Bay"),metrics=c("portcalls","import"),period=period)
      b<-pw_summarise(l,c("Demo Harbour","Demo Bay"),metrics=c("portcalls","import"),period=period)
      attr(a,"pw_provenance")<-NULL;attr(b,"pw_provenance")<-NULL
      stopifnot(isTRUE(all.equal(a,b)))
    }
    a<-pw_panel(db,"Demo Harbour","2024-02-10","2024-02-12",metrics="portcalls")
    b<-pw_panel(l,"Demo Harbour","2024-02-10","2024-02-12",metrics="portcalls")
    attr(a,"pw_provenance")<-NULL;attr(b,"pw_provenance")<-NULL
    stopifnot(isTRUE(all.equal(a,b)))
    a<-pw_anomalies(db,"Demo Bay","2024-02-01","2024-02-15",window=14)
    b<-pw_anomalies(l,"Demo Bay","2024-02-01","2024-02-15",window=14)
    attr(a,"pw_provenance")<-NULL;attr(b,"pw_provenance")<-NULL
    stopifnot(isTRUE(all.equal(a,b)))
    stopifnot(inherits(try(pw_lake_select(l,max_rows=1),silent=TRUE),"try-error"))
    stopifnot(inherits(try(pw_lake_build(d,p),silent=TRUE),"try-error"))
    # Explicit snapshot revisions: same key, different values, separate paths.
    d2<-d; old<-d2$portcalls[1]; d2$portcalls[1]<-0
    attr(d2,"pw_provenance")<-list(kind="synthetic",retrieved_utc="2024-04-02T00:00:00Z")
    p2<-file.path(work,"lake-B")
    pw_lake_build(d2,p2)
    l2<-pw_lake_open(p2);on.exit(pw_lake_close(l2),add=TRUE)
    stopifnot(pw_select(l,"Demo Bay","2024-01-01","2024-01-01")$portcalls==old,
              pw_select(l2,"Demo Bay","2024-01-01","2024-01-01")$portcalls==0,
              attr(pw_select(l2),"pw_provenance")$retrieved_utc=="2024-04-02T00:00:00Z")
    # Explicit unreported rows remain unreported after either backend.
    panel<-pw_panel(db,ports="Demo Harbour",start="2024-02-01",end="2024-02-29",metrics="portcalls")
    pp<-file.path(work,"dense")
    pw_lake_build(panel,pp)
    lp<-pw_lake_open(pp);on.exit(pw_lake_close(lp),add=TRUE)
    mp<-pw_summarise(panel,metrics="portcalls")
    ml<-pw_summarise(lp,metrics="portcalls")
    attr(mp,"pw_provenance")<-NULL;attr(ml,"pw_provenance")<-NULL
    stopifnot(mp$reported_days==28,ml$reported_days==28,is.na(ml$total),isTRUE(all.equal(mp,ml)))
    stopifnot("reported"%in%names(pw_select(lp,fields="portcalls")))
    # Bad keys and data fail with no final archive.
    bad<-rbind(d,d[1,]);f2<-file.path(work,"duplicate.csv")
    utils::write.csv(bad,f2,row.names=FALSE)
    badpath<-file.path(work,"bad")
    stopifnot(inherits(try(pw_lake_build(f2,badpath),silent=TRUE),"try-error"),!file.exists(badpath))
    bad<-d;bad$portcalls[1]<- -1;utils::write.csv(bad,f2,row.names=FALSE)
    stopifnot(inherits(try(pw_lake_build(f2,badpath),silent=TRUE),"try-error"),!file.exists(badpath))
    bad<-d;bad$date<-as.character(bad$date);bad$date[1]<-"2024-02-30";utils::write.csv(bad,f2,row.names=FALSE)
    stopifnot(inherits(try(pw_lake_build(f2,badpath),silent=TRUE),"try-error"),!file.exists(badpath))
  }
  tryCatch(run(),finally=unlink(work,recursive=TRUE))
}
